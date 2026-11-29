#!/usr/bin/env python3
"""Test the built app's signed network policy without opening a genome or the app's container."""
import errno
import pathlib
import plistlib
import socket
import subprocess
import sys
import tempfile

# Send no application data. Return the kernel's connect result to the harness.
PROBE = """
#include <arpa/inet.h>
#include <errno.h>
#include <stdlib.h>
#include <sys/socket.h>
#include <unistd.h>
int main(int argc, char **argv) {
    if (argc != 2) return 100;
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return 101;
    struct sockaddr_in addr = {
        .sin_len = sizeof(addr), .sin_family = AF_INET,
        .sin_port = htons(atoi(argv[1])), .sin_addr.s_addr = htonl(INADDR_LOOPBACK)
    };
    int result = connect(fd, (const struct sockaddr *)&addr, sizeof(addr)) == 0 ? 0 : errno;
    close(fd);
    return result;
}
"""

def main(app):
    entitlements = subprocess.check_output(["codesign", "-d", "--xml", "--entitlements", "-", app])
    with tempfile.TemporaryDirectory(prefix="dna-offline-probe-") as scratch, socket.socket() as server:
        root = pathlib.Path(scratch)
        bundle = root / "Probe.app"
        binary = bundle / "Contents/MacOS/Probe"
        binary.parent.mkdir(parents=True)
        (bundle / "Contents/Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": "ai.shadowfetch.dnaengine.offline-policy-test",
            "CFBundleExecutable": "Probe", "CFBundlePackageType": "APPL",
        }))
        source = root / "probe.c"
        source.write_text(PROBE)
        subprocess.run(["xcrun", "clang", "-Wall", "-Werror", source, "-o", binary], check=True)
        server.bind(("127.0.0.1", 0))
        server.listen()
        port = str(server.getsockname()[1])
        subprocess.run([binary, port], check=True)
        policy = root / "entitlements.plist"
        policy.write_bytes(entitlements)
        subprocess.run(["codesign", "--force", "--sign", "-", "--options", "runtime",
                        "--entitlements", policy, bundle], check=True)
        result = subprocess.run([binary, port])
        if result.returncode not in (errno.EPERM, errno.EACCES):
            sys.exit(f"Expected macOS to deny the sandboxed connect, got {result.returncode}")
    print("Offline policy passed: loopback listener reachable by control, denied by signed sandbox.")

if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Usage: python3 Tools/check_offline_sandbox.py '/path/to/DNA Engine.app'")
    main(sys.argv[1])

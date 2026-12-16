"""Refuse to push an image that carries a secret.

Usage: docker export <container> | python -I image-secret-check.py <image-name>
Exit 0 = clean, 1 = secret found (the push must not happen).

Why: every akashtripathi/* repository on Docker Hub is public. ai-service:1.0.5 was pushed with
/app/.env and /app/.idea/workspace.xml inside it; bots pulled it and spent the Gemini balance
with the key (Dec 2026). Prints only paths and the last 4 characters of anything it finds."""
import re
import sys
import tarfile

BAD_NAME = re.compile(r"(^|/)(\.env(\.[\w-]+)?|\.idea/workspace\.xml|values-secret[\w.-]*|id_rsa|id_ed25519|"
                      r"credentials\.json|service-account[\w.-]*\.json|\.npmrc|\.git-credentials)$")
# .env.example / .env.sample hold placeholders, not secrets.
ALLOWED_NAME = re.compile(r"\.env\.(example|sample|template|dist)$")
SECRET = {
    "google-key": re.compile(rb"AIza[0-9A-Za-z_-]{35}|AQ\.[A-Za-z0-9_-]{45,52}"),
    "openai-key": re.compile(rb"sk-(?:proj-)?[A-Za-z0-9_-]{32,}"),
    "razorpay-live-key": re.compile(rb"rzp_live_[A-Za-z0-9]{10,}"),
    # The header alone is not a key: creator-ui's form shows "-----BEGIN ... MIIC..." as a hint.
    "private-key": re.compile(rb"-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----(?:\s|\\n)*[A-Za-z0-9+/=]{64}"),
}
# Values are searched only where our own code lands; base-image system files are skipped.
APP_PATH = re.compile(r"^(app|workspace|srv|opt/app|usr/share/nginx/html|usr/src/app|code|service)/")
SKIP_EXT = (".so", ".png", ".jpg", ".jpeg", ".gif", ".webp", ".woff", ".woff2", ".ttf", ".mp3", ".mp4", ".wav")


def findings(stream):
    with tarfile.open(fileobj=stream, mode="r|*") as tar:
        for member in tar:
            if not member.isfile():
                continue
            name = member.name.lstrip("./")
            if BAD_NAME.search(name) and not ALLOWED_NAME.search(name):
                yield f"secret file /{name}"
            if APP_PATH.match(name) and member.size < 5_000_000 and not name.endswith(SKIP_EXT):
                data = tar.extractfile(member).read()
                for kind, rx in SECRET.items():
                    for match in {m.group(0) for m in rx.finditer(data)}:
                        tail = "" if kind == "private-key" else " ending " + match[-4:].decode("ascii", "replace")
                        yield f"{kind}{tail} in /{name}"


def main():
    image = sys.argv[1] if len(sys.argv) > 1 else "image"
    found = sorted(set(findings(sys.stdin.buffer)))
    if found:
        print(f"  SECRET CHECK FAILED for {image} -- not pushing:")
        for f in found:
            print(f"    - {f}")
        print("  Fix the Dockerfile / .dockerignore so these never enter the image.")
        sys.exit(1)
    print(f"  secret check: {image} is clean")


main()

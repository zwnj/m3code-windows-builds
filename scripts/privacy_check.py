"""Heuristic gate, not a security audit. Every finding must be reviewed explicitly."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

PATTERNS = re.compile(
    r'ingest\.t3\.codes|(?:app|us|eu|us\.i|eu\.i)\.posthog\.com|'
    r'api\.axiom\.co|(?:api|ingest)\.sentry\.io|'
    r'new\s+PostHog\s*\(|posthog\s*\.\s*(?:init|capture|identify)\s*\(|'
    r'new\s+OTLP(?:Trace|Metric|Log)Exporter\s*\(|Sentry\s*\.\s*init\s*\(',
    re.IGNORECASE,
)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('root', type=Path)
    parser.add_argument('allowlist', type=Path)
    args = parser.parse_args()
    allowed = json.loads(args.allowlist.read_text(encoding='utf-8'))
    if not isinstance(allowed, dict) or any(not isinstance(v, str) or not v.strip() for v in allowed.values()):
        raise ValueError('Allowlist must map finding IDs to review reasons')
    files = subprocess.check_output(
        ['git', '-C', str(args.root), 'ls-files', '--cached', '--others', '--exclude-standard', '-z']
    ).decode().split('\0')
    failures = []
    count = 0
    for name in files:
        p = Path(name)
        if not p.parts or p.parts[0] not in ('apps', 'packages', 'native'):
            continue
        if p.suffix not in ('.ts', '.tsx', '.js', '.mjs', '.cjs', '.rs', '.kt', '.java', '.json', '.swift'):
            continue
        if any(part in ('test', 'tests', '__tests__', 'fixtures', 'marketing') for part in p.parts) or re.search(r'\.(test|spec)\.', p.name):
            continue
        text = (args.root / p).read_text(encoding='utf-8', errors='replace')
        count += 1
        for number, line in enumerate(text.splitlines(), 1):
            if PATTERNS.search(line):
                key = hashlib.sha256((name + '\n' + line.strip()).encode()).hexdigest()
                if key not in allowed:
                    failures.append(f'{name}:{number}: {key} {line.strip()[:250]}')
    print(f'Privacy gate scanned {count} source files.')
    if not count:
        raise RuntimeError('No source files scanned')
    if failures:
        print('\n'.join(failures))
        raise SystemExit('Unreviewed telemetry indicators: publication blocked')
    print('No unreviewed known telemetry indicators (not proof of zero telemetry).')


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""Gives idlc-generated classes their constants as static members, as rosidl does.

idlc emits the constants of struct X in `namespace X_Constants { const T NAME = V; }` next to the class,
so rclcpp code such as `lifecycle_msgs::msg::State::PRIMARY_STATE_ACTIVE` or
`action_msgs::msg::GoalStatus::STATUS_SUCCEEDED` does not compile. This adds
`static constexpr T NAME = X_Constants::NAME;` to class X (the X_Constants namespace stays, for code that
uses it). Header-only; idempotent. Usage: add_constant_members.py DIR...
"""
import os
import re
import sys

NAMESPACE = re.compile(r'^namespace\s+(\w+)_Constants\s*\{(.*?)^\}', re.M | re.S)
CONSTANT = re.compile(r'^\s*(?:static\s+)?const\s+([\w:]+)\s+(\w+)\s*=\s*[^;]+;', re.M)
MARKER = '// rosidl-style constant members'


def process(path):
    with open(path, encoding='utf-8') as f:
        text = f.read()
    if MARKER in text or '_Constants' not in text:
        return False
    changed = False
    for ns in reversed(list(NAMESPACE.finditer(text))):  # back to front: earlier offsets stay valid
        cls, body = ns.group(1), ns.group(2)
        constants = CONSTANT.findall(body)
        if not constants:
            continue
        # class X ... { ... public:  (the first public section after the class head)
        head = re.compile(r'^class\s+' + re.escape(cls) + r'\s*(?:\{|$)', re.M).search(text, ns.end())
        if not head:
            continue
        public = re.compile(r'^public:[ \t]*$', re.M).search(text, head.end())
        if not public:
            continue
        lines = ['    ' + MARKER]
        for ctype, name in constants:
            lines.append('    static constexpr %s %s = %s_Constants::%s;' % (ctype, name, cls, name))
        insert = '\n' + '\n'.join(lines)
        text = text[:public.end()] + insert + text[public.end():]
        changed = True
    if changed:
        with open(path, 'w', encoding='utf-8') as f:
            f.write(text)
    return changed


def main(argv):
    count = 0
    for root_dir in argv[1:] or ['.']:
        for root, _, files in os.walk(root_dir):
            for name in files:
                if name.endswith('_cyclone.hpp') and process(os.path.join(root, name)):
                    count += 1
    print('add_constant_members: %d header(s) updated' % count)


if __name__ == '__main__':
    main(sys.argv)

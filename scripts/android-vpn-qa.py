import re
import shlex
import subprocess
import sys
import time
from pathlib import Path
from urllib.parse import urlencode
import xml.etree.ElementTree as ET

PKG = 'io.github.circuitwizard_si.relaydeck'
PREFS = f'/data/user/0/{PKG}/shared_prefs/FlutterSharedPreferences.xml'
apk, stage = sys.argv[1:]

def adb(*args):
    p = subprocess.run(['adb', *args], check=True, capture_output=True, timeout=45)
    return p.stdout

def shell(*args):
    return adb('shell', *args)

def ui():
    shell('rm', '-f', '/sdcard/relaydeck.xml')
    shell('uiautomator', 'dump', '/sdcard/relaydeck.xml')
    xml = adb('exec-out', 'cat', '/sdcard/relaydeck.xml')
    Path(f'{stage}-window.xml').write_bytes(xml)
    return [(n.get('text') or n.get('content-desc') or '', n.attrib) for n in ET.fromstring(xml).iter('node')]

def tap(pattern, optional=False, timeout=20):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        try:
            for label, attrs in ui():
                if re.search(pattern, label, re.I):
                    x0, y0, x1, y1 = map(int, re.findall(r'\d+', attrs['bounds']))
                    shell('input', 'tap', str((x0+x1)//2), str((y0+y1)//2))
                    print('Tapped', label.splitlines()[0])
                    return True
        except (subprocess.CalledProcessError, ET.ParseError):
            time.sleep(1)
    if not optional:
        raise RuntimeError(f'{pattern} not found')
    return False

def wait_for_profile():
    for _ in range(9):
        try:
            if any('Active profile name' in label or label.startswith('Choose region') for label, _ in ui()):
                return
        except (subprocess.CalledProcessError, ET.ParseError):
            pass
        time.sleep(1)
    raise RuntimeError('Synthetic subscription did not become active')

def start():
    shell('am', 'start', '-n', PKG+'/com.hiddify.hiddify.MainActivity')
    time.sleep(2)

def configure(protected):
    shell('am', 'force-stop', PKG)
    preferences = ET.fromstring(adb('exec-out', 'cat', PREFS))
    for name, kind, value in [
        ('flutter.intro_completed', 'boolean', 'true'),
        ('flutter.connection-test-url', 'string', 'http://192.0.2.99:18314/probe'),
        ('flutter.relaydeck-leak-protection', 'boolean', 'true' if protected else 'false'),
        ('flutter.mtu', 'int', '1500'),
    ]:
        for entry in list(preferences):
            if entry.get('name') == name:
                preferences.remove(entry)
        entry = ET.SubElement(preferences, kind, name=name)
        if kind in ('boolean', 'int'):
            entry.set('value', value)
        else:
            entry.text = value
    local = Path('/tmp/relaydeck-qa-prefs.xml')
    local.write_bytes(ET.tostring(preferences, encoding='utf-8', xml_declaration=True))
    adb('push', str(local), '/data/local/tmp/relaydeck-qa-prefs.xml')
    shell(f'cat /data/local/tmp/relaydeck-qa-prefs.xml > {PREFS}')

def main():
    adb('install', '-r', apk)
    shell('pm', 'grant', PKG, 'android.permission.POST_NOTIFICATIONS')
    start()
    time.sleep(3)
    configure(False)
    start()
    tap(r'^(?:Ignore|Dismiss|Not now)$', optional=True, timeout=5)
    if stage == 'baseline':
        tap(r'^Ignore$', optional=True, timeout=8)
    if not any('Active profile name' in label or label.startswith('Choose region') for label, _ in ui()):
        query = urlencode({'url': 'http://10.0.2.2:18311/qa.json', 'name': 'VPN-QA'})
        link = shlex.quote('relaydeck://import?' + query)
        print(shell(f'am start -a android.intent.action.VIEW -d {link} {PKG}').decode())
        tap(r'^OK$')
        wait_for_profile()
    configure(False)
    start()
    shell('appops', 'set', PKG, 'ACTIVATE_VPN', 'allow')
    tap(r'^Tap to connect')
    tap(r'^OK$|^Allow$', optional=True, timeout=10)
    time.sleep(8)
    state = shell('dumpsys', 'connectivity').decode()
    Path(f'{stage}-connectivity.log').write_text(state)
    if not re.search(r'ni\{VPN CONNECTED|Transports: (?:\w+\|)*VPN\b', state):
        raise RuntimeError('No Android VPN transport')
    messages = shell('dumpsys', 'notification').decode()
    Path(f'{stage}-notification.log').write_text(messages)
    def request(path, host='10.0.2.2'):
        browser = 'io.github.circuitwizard_si.relaydeck.testbrowser/.Browser'
        shell('am', 'force-stop', browser.split('/')[0])
        shell('am', 'start', '-n', browser, '-a', 'android.intent.action.VIEW', '-d', f'http://{host}:18314/{path}')
        time.sleep(3)
        shell('am', 'force-stop', browser.split('/')[0])
        start()

    request('initial-rule')
    for mode in ('Global', 'Direct', 'Rule'):
        tap(r'^' + mode + r'$')
        time.sleep(5)
        Path(mode + '.png').write_bytes(adb('exec-out', 'screencap', '-p'))
        request('mode-' + mode.lower())
        if mode == 'Rule':
            request('rule-proxy', '192.0.2.99')
    fixture = Path('fixture-candidate.log').read_text()
    print('Observed:', '\n'.join(line for line in fixture.splitlines() if re.search(r'initial-rule|mode-|rule-proxy', line)))
    assert re.search(r'PROXIED .*GET /mode-global ', fixture), 'Global traffic did not use the node'
    assert 'DIRECT /initial-rule' in fixture and 'DIRECT /mode-rule' in fixture, 'Rule mode did not route LAN direct'
    assert 'DIRECT /mode-direct' in fixture, 'Direct mode did not reach the local network'
    assert re.search(r'PROXIED .*GET /rule-proxy ', fixture), 'Rule mode did not proxy external traffic'
    configure(True)
    start()
    assert any(('Direct' in label and attrs.get('enabled') == 'false') or 'unavailable while leak protection' in label for label, attrs in ui()), 'Direct not visibly blocked by protection'
    tap(r'^Tap to connect')
    time.sleep(7)
    print('VPN active, checking browser via the selected node')
    shell('cmd', 'statusbar', 'expand-notifications')
    time.sleep(1)
    Path(f'{stage}-notification.png').write_bytes(adb('exec-out', 'screencap', '-p'))
    shell('cmd', 'statusbar', 'collapse')
    url = f'http://192.0.2.99:18314/{stage}-page'
    browser = 'io.github.circuitwizard_si.relaydeck.testbrowser/.Browser'
    opened = shell('am', 'start', '-n', browser, '-a', 'android.intent.action.VIEW', '-d', url).decode()
    print(opened.strip())
    time.sleep(8)
    Path(f'{stage}-page.png').write_bytes(adb('exec-out', 'screencap', '-p'))
    fixture = Path('fixture-candidate.log' if stage == 'candidate' else 'fixture.log').read_text()
    print('\n'.join(sorted(set(line for line in fixture.splitlines() if line.startswith('PROXIED')))))
    assert f'GET /{stage}-page ' in fixture, 'Browser did not reach the test page through a node'
    assert ' /probe ' in fixture, 'Node test did not reach the test site'
    rendered = adb('logcat', '-d', '-s', 'RelayDeckQABrowser').decode()
    assert 'VPN passage confirmed' in rendered, 'Browser did not render the proxied response'
    print('Verified: VPN established, node test and browser traffic used the SOCKS tunnel')
    if stage == 'candidate':
        aapt = next(Path('/usr/local/lib/android/sdk/build-tools').glob('*/aapt'), None)
        if aapt:
            resources = subprocess.check_output([str(aapt), 'dump', 'resources', apk], text=True)
            icon = re.search(r'resource (0x[0-9a-f]+) .*:drawable/ic_relaydeck_mark:', resources)
            assert icon and icon.group(1) in messages, 'New notification resource was not posted'

try:
    main()
finally:
    try:
        Path(f'{stage}-last.png').write_bytes(adb('exec-out', 'screencap', '-p'))
        shell('am', 'force-stop', PKG)
    except subprocess.SubprocessError:
        pass

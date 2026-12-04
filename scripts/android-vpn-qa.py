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
    p = subprocess.run(['adb', *args], check=True, capture_output=True, timeout=15)
    return p.stdout

def shell(*args):
    return adb('shell', *args)

def ui():
    shell('rm', '-f', '/sdcard/relaydeck.xml')
    shell('uiautomator', 'dump', '/sdcard/relaydeck.xml')
    xml = adb('exec-out', 'cat', '/sdcard/relaydeck.xml')
    Path(f'{stage}-window.xml').write_bytes(xml)
    return [(n.get('text') or n.get('content-desc') or '', n.attrib) for n in ET.fromstring(xml).iter('node')]

def tap(pattern, optional=False, timeout=20, swipe=False):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        try:
            for label, attrs in ui():
                if re.search(pattern, label, re.I):
                    x0, y0, x1, y1 = map(int, re.findall(r'\d+', attrs['bounds']))
                    shell('input', 'tap', str((x0+x1)//2), str((y0+y1)//2))
                    print('Tapped', label.splitlines()[0])
                    return True
            if swipe:
                shell('input', 'swipe', '350', '1200', '350', '420', '280')
            time.sleep(0.3)
        except subprocess.CalledProcessError as error:
            if b'device' in error.stderr and any(x in error.stderr for x in (b'not found', b'offline')):
                raise RuntimeError('Android emulator lost its ADB connection') from error
            time.sleep(1)
        except ET.ParseError:
            time.sleep(1)
    if not optional:
        raise RuntimeError(f'{pattern} not found')
    return False

def wait_for_profile():
    for _ in range(17):
        try:
            if any('Active profile name' in label or label.startswith('Choose region') for label, _ in ui()):
                return
        except (subprocess.CalledProcessError, ET.ParseError):
            pass
        time.sleep(1)
    print([label for label, _ in ui()])
    raise RuntimeError('Synthetic subscription did not become active')

def start():
    shell('am', 'start', '-n', PKG+'/com.hiddify.hiddify.MainActivity')
    # Android can expose Flutter semantics while the launch overlay still
    # owns the touch target. Wait for the foreground window to accept input.
    time.sleep(9)

def configure(protected):
    shell('am', 'force-stop', PKG)
    preferences = ET.fromstring(adb('exec-out', 'cat', PREFS))
    for name, kind, value in [
        ('flutter.intro_completed', 'boolean', 'true'),
        ('flutter.ipinfo-url', 'string', 'http://192.0.2.99:28314/ipinfo'),
        ('flutter.connection-test-url', 'string', 'http://192.0.2.99:28314/probe'),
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
    configure(True)
    start()
    tap(r'^(?:Ignore|Dismiss|Not now)$', optional=True, timeout=5)
    if stage == 'baseline':
        tap(r'^Ignore$', optional=True, timeout=8)
    if not any('Active profile name' in label or label.startswith('Choose region') for label, _ in ui()):
        query = urlencode({'url': 'http://10.0.2.2:28311/qa.json', 'name': 'VPN-QA'})
        link = shlex.quote('relaydeck://import?' + query)
        print(shell(f'am start -a android.intent.action.VIEW -d {link} {PKG}').decode())
        tap(r'^OK$|^Add$', optional=True, timeout=25)
        wait_for_profile()
    configure(True)
    start()
    shell('appops', 'set', PKG, 'ACTIVATE_VPN', 'allow')
    Path('home-before.png').write_bytes(adb('exec-out', 'screencap', '-p'))
    tap(r'^Tap to connect')
    tap(r'^OK$|^Allow$', optional=True, timeout=3)
    for _ in range(10):
        state = shell('dumpsys', 'connectivity').decode()
        if re.search(r'ni\{VPN CONNECTED|Transports: (?:\w+\|)*VPN\b', state):
            break
        time.sleep(2)
    Path(f'{stage}-connectivity.log').write_text(state)
    if not re.search(r'ni\{VPN CONNECTED|Transports: (?:\w+\|)*VPN\b', state):
        raise RuntimeError('No Android VPN transport')
    print('Android VPN transport connected')
    def request(path, host='10.0.2.2'):
        browser = 'io.github.circuitwizard_si.relaydeck.testbrowser/.Browser'
        shell('am', 'force-stop', browser.split('/')[0])
        shell('am', 'start', '-n', browser, '-a', 'android.intent.action.VIEW', '-d', f'http://{host}:28314/{path}')
        time.sleep(3)
        shell('am', 'force-stop', browser.split('/')[0])
        shell('am', 'start', '-n', PKG+'/com.hiddify.hiddify.MainActivity')

    def verify_outlet(name, port):
        end = time.monotonic() + 85
        while time.monotonic() < end:
            request(name, '192.0.2.99')
            log = Path('fixture-candidate.log').read_text()
            if f'HTTP {port} /{name}' in log:
                print(f'Actual traffic for {name} reached SOCKS {port}')
                return
        raise RuntimeError(f'Outlet for {name} never reached SOCKS {port}')

    tap(r'^Choose region')
    tap(r'^Japan(?:\n|$)')
    verify_outlet('home-JP', 28313)
    tap(r'Active proxy', swipe=True)
    tap(r'^Region.*🇯🇵', swipe=True)
    tap(r'Japan')
    tap(r'Hong Kong')
    shell('input', 'keyevent', '4')
    shell('input', 'keyevent', '4')
    assert any(label.startswith('Hong Kong') for label, _ in ui()), 'Home does not reflect Nodes selection'
    verify_outlet('nodes-HK', 28312)
    messages = shell('dumpsys', 'notification').decode()
    Path(f'{stage}-notification.log').write_text(messages)

try:
    main()
finally:
    try:
        Path(f'{stage}-last.png').write_bytes(adb('exec-out', 'screencap', '-p'))
        shell('am', 'force-stop', PKG)
    except subprocess.SubprocessError:
        pass

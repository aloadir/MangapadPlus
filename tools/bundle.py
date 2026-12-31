from pathlib import Path
import plistlib
import sys
from PIL import Image, ImageDraw

NAME = 'MangaPadPlus'
ID = 'io.github.mangapadplus'
CBZ = ID + '.cbz'
TYPES = [CBZ, 'public.zip-archive', 'com.adobe.pdf', 'public.jpeg', 'public.png', 'com.compuserve.gif']
SIZES = [29, 40, 76]


def generate(folder):
    app = folder / 'Applications' / (NAME + '.app')
    app.mkdir(parents=True, exist_ok=True)
    for code in ('es', 'it', 'pl', 'fr', 'de'):
        source = Path(__file__).resolve().parents[1] / 'app' / 'locales' / (code + '.json')
        (app / ('ui-' + code + '.json')).write_bytes(source.read_bytes())
    icons = []
    for size in SIZES:
        icon = Image.new('RGB', (320, 320), '#202333')
        pen = ImageDraw.Draw(icon)
        pen.rounded_rectangle((44, 54, 195, 266), 14, fill='#fff8e8')
        pen.rectangle((66, 72, 173, 148), fill='#d64250')
        pen.rectangle((66, 164, 114, 246), fill='#202333')
        pen.rectangle((128, 164, 173, 246), fill='#202333')
        pen.rectangle((211, 144, 295, 170), fill='#fff8e8')
        pen.rectangle((240, 115, 266, 199), fill='#fff8e8')
        icons.append(f'Icon-{size}.png')
        icon.resize((size, size), Image.Resampling.LANCZOS).save(app / icons[-1])
    info = dict(CFBundleName=NAME, CFBundleDisplayName='MangaPad+', CFBundleExecutable=NAME,
                CFBundleIdentifier=ID, CFBundlePackageType='APPL', CFBundleInfoDictionaryVersion='6.0',
                CFBundleDevelopmentRegion='en', CFBundleLocalizations=['en','pt-BR','es-419','it','pl','fr','de'],
                CFBundleVersion='43', CFBundleShortVersionString='1.1.0', MinimumOSVersion='9.0',
                UIDeviceFamily=[2], UIRequiredDeviceCapabilities=['armv7'], LSRequiresIPhoneOS=True,
                CFBundleIconFiles=icons, UIViewControllerBasedStatusBarAppearance=True,
                NSAppTransportSecurity={'NSAllowsArbitraryLoads': True},
                UISupportedInterfaceOrientations=['UIInterfaceOrientation' + x for x in
                    ('Portrait', 'PortraitUpsideDown', 'LandscapeLeft', 'LandscapeRight')],
                CFBundleDocumentTypes=[dict(CFBundleTypeName='Comics', CFBundleTypeRole='Viewer',
                    LSHandlerRank='Alternate', LSItemContentTypes=TYPES + ['public.archive', 'com.pkware.zip-archive',
                        'com.macitbetter.cbz', 'org.idpf.comicbook+zip', 'public.image'],
                    CFBundleTypeExtensions=['cbz', 'CBZ', 'zip', 'ZIP', 'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'tif', 'tiff', 'pdf'],
                    CFBundleTypeMIMETypes=['application/vnd.comicbook+zip', 'application/x-cbz', 'application/zip', 'application/pdf'])],
                UTExportedTypeDeclarations=[dict(UTTypeIdentifier=CBZ, UTTypeDescription='Comic Book ZIP', UTTypeConformsTo=['public.zip-archive', 'public.data'],
                    UTTypeTagSpecification={'public.filename-extension': ['cbz', 'CBZ'],
                        'public.mime-type': ['application/vnd.comicbook+zip', 'application/x-cbz']})])
    entitlements = {'application-identifier': ID, 'platform-application': True,
                    'com.apple.private.security.no-container': True,
                    'com.apple.developer.icloud-services': ['CloudDocuments'],
                    'com.apple.developer.icloud-container-identifiers': ['com.apple.CloudDocs'],
                    'com.apple.developer.ubiquity-container-identifiers': ['com.apple.CloudDocs']}
    (app / 'Info.plist').write_bytes(plistlib.dumps(info))
    (folder.parent / 'entitlements.plist').write_bytes(plistlib.dumps(entitlements))
    control = folder / 'DEBIAN'
    control.mkdir(exist_ok=True)
    (control / 'control').write_text(f"""Package: {ID}
Name: MangaPadPlus
Version: 1.1.0~rc.3
Architecture: iphoneos-arm
Depends: firmware (>= 9.0)
Maintainer: MangaPadPlus
Section: Applications
Description: Manga, comic and PDF reader for iPad with offline downloads and Wi-Fi transfer
""")
    for name, body in {
        'postinst': """if [ "$1" = configure ]; then
  base=/var/mobile/Documents/MangaPadPlus
  mkdir -p "$base/Manga"
  chown 501:501 "$base" "$base/Manga"
  su mobile -c uicache
fi""",
        'postrm': 'if [ "$1" = remove ] || [ "$1" = purge ]; then su mobile -c uicache; fi'
    }.items():
        script = control / name
        script.write_text('#!/bin/sh\nset -e\n' + body + '\n')
        script.chmod(0o755)


if __name__ == '__main__':
    generate(Path(sys.argv[1]))

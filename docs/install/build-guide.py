import base64, subprocess, sys, os
def img(name, w):
    if not os.path.exists(name): return ""
    d=base64.b64encode(open(name,"rb").read()).decode()
    return f'<img src="data:image/png;base64,{d}" style="width:{w}">'
steps=[
 ("Drag the app into Applications","앱을 Applications 폴더로 옮기기",
  "Open the downloaded <b>HWP2DOC-1.1.0.dmg</b>. In the window that appears, drag <b>HWP2DOC</b> onto the <b>Applications</b> folder.",
  "내려받은 <b>HWP2DOC-1.1.0.dmg</b>를 엽니다. 나타난 창에서 <b>HWP2DOC</b>를 <b>Applications</b> 폴더로 끌어다 놓습니다.",
  img("01-dmg-window.png","88%")),
 ("Open it. If macOS stops it, click Done","열기. macOS가 막으면 완료 누르기",
  "Open <b>Applications</b> and double click <b>HWP2DOC</b>. If it opens, skip to step 5. HWP2DOC is not notarized by Apple, so on many Macs macOS shows <i>\"HWP2DOC.app\" Not Opened</i> the first time. Click <b>Done</b>. Do not click <b>Move to Trash</b>, and do not press Return, because that button is the default.",
  "<b>Applications</b>에서 <b>HWP2DOC</b>를 두 번 클릭합니다. 바로 열리면 5단계로 넘어가세요. Apple 공증을 받지 않은 앱이라 처음 열 때 macOS가 <i>\"HWP2DOC.app\" Not Opened</i> 창을 띄울 수 있습니다. <b>완료(Done)</b>를 누르세요. <b>휴지통으로 이동</b>을 누르거나 Return 키를 누르지 마세요. 그 버튼이 기본값입니다.",
  img("02-blocked.png","42%")),
 ("Allow it in Privacy & Security","개인정보 보호 및 보안에서 허용하기",
  "Only if macOS stopped HWP2DOC: open <b>System Settings</b> and choose <b>Privacy &amp; Security</b>. Scroll down to <b>Security</b>. Next to <i>\"HWP2DOC\" was blocked to protect your Mac</i>, click <b>Open Anyway</b>.",
  "macOS가 HWP2DOC를 막은 경우에만: <b>시스템 설정</b>을 열고 <b>개인정보 보호 및 보안</b>을 선택합니다. 아래의 <b>보안</b>까지 스크롤합니다. <i>\"HWP2DOC\" 앱이 차단되었습니다</i> 옆의 <b>그래도 열기</b>를 누릅니다.",
  img("03-open-anyway.png","70%")),
 ("Confirm","확인하기",
  "Only if macOS stopped HWP2DOC: confirm with Touch ID or your password, then click <b>Open</b>. macOS asks only this once. From now on HWP2DOC opens normally.",
  "macOS가 HWP2DOC를 막은 경우에만: Touch ID나 암호로 확인한 뒤 <b>열기</b>를 누릅니다. 이 과정은 처음 한 번뿐이며, 이후에는 그냥 열립니다.",
  img("04-confirm.png","42%")),
 ("Convert your documents","문서 변환하기",
  "<b>HWP or HWPX to Word:</b> double click a .hwp or .hwpx file, or drop it on HWP2DOC. The Word file is saved next to the original.<br><b>Word to HWPX:</b> right click a .docx in Finder and choose <b>Services</b>, then <b>Convert to HWPX</b>. The HWPX file is saved next to the original.",
  "<b>HWP, HWPX → Word:</b> .hwp 또는 .hwpx 파일을 두 번 클릭하거나 HWP2DOC 위에 끌어다 놓으면 같은 폴더에 Word 파일이 생깁니다.<br><b>Word → HWPX:</b> Finder에서 .docx 파일을 오른쪽 클릭하고 <b>서비스</b>에서 <b>Convert to HWPX</b>를 고르면 같은 폴더에 HWPX 파일이 생깁니다.",
  img("05-convert.png","55%")),
]
body=""
for i,(t,tk,e,k,im) in enumerate(steps,1):
    body+=f'<section><div class="n">{i}</div><div class="c"><h2>{t}<span>{tk}</span></h2><p>{e}</p><p class="ko">{k}</p>{"<div class=shot>"+im+"</div>" if im else ""}</div></section>'
html=f'''<!DOCTYPE html><html><head><meta charset="utf-8"><title>Installing HWP2DOC 1.1.0</title><style>
@page{{size:A4;margin:16mm 16mm 16mm 16mm}}
body{{font-family:"Noto Sans CJK KR","DejaVu Sans",sans-serif;color:#24262B;font-size:10.5pt;line-height:1.5}}
header{{display:flex;align-items:center;gap:14px;border-bottom:2px solid #185ABD;padding-bottom:10px;margin-bottom:14px}}
header img{{width:56px}} h1{{margin:0;font-size:20pt}} h1 span{{display:block;font-size:11pt;color:#6B7180;font-weight:normal}}
section{{display:flex;gap:12px;margin:0 0 14px;break-inside:avoid}}
.n{{flex:none;width:28px;height:28px;border-radius:14px;background:#185ABD;color:#fff;font-weight:bold;text-align:center;line-height:28px}}
.c{{flex:1}} h2{{margin:2px 0 4px;font-size:13pt}} h2 span{{font-size:10.5pt;color:#6B7180;font-weight:normal;margin-left:8px}}
p{{margin:3px 0}} .ko{{color:#4A4F5A}} .shot{{margin-top:8px}} .shot img{{border:1px solid #D9DCE3;border-radius:8px}}
footer{{margin-top:12px;border-top:1px solid #D9DCE3;padding-top:8px;font-size:9pt;color:#6B7180}}
</style></head><body>
<header>{img("../../assets/hwp2doc-logo-256.png","56px")}<h1>Installing HWP2DOC 1.1.0<span>HWP2DOC 설치 안내</span></h1></header>
{body}
<footer><b>Uninstall · 삭제:</b> double click <b>Uninstall HWP2DOC.command</b> in this disk image. 디스크 이미지의 <b>Uninstall HWP2DOC.command</b>를 두 번 클릭하세요.<br>
Help and source code · 도움말과 소스 코드: https://github.com/drjcho/HWP2DOC</footer>
</body></html>'''
open("guide.html","w").write(html)
subprocess.run(["google-chrome","--headless","--no-sandbox","--disable-gpu","--no-pdf-header-footer",f"--print-to-pdf=Install Guide.pdf","guide.html"],check=True,capture_output=True)
os.remove("guide.html")

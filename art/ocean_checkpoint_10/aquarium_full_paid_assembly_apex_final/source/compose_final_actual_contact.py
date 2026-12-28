"""One concise grouped delivery image, actual rendered source art only.
No rerender of exterior or fake screenshot. Larger full colorful cutaway
and previously accepted exact exterior geometry visual."""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import json,hashlib
R=Path(__file__).resolve().parents[1];A=R.parent;P=R/'previews';D=R/'reports'
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
s=A/'aquarium_unified_shell_entrance_final'
e=json.loads((s/'reports/ActualPreview_Exterior.json').read_text());ep=s/e['RenderedPNGRelative'];assert sha(ep)==e['RenderedPNGSHA256']
i=json.loads((D/'ACTUAL_884_PREVIEW_Section_PROOF.json').read_text());ip=R/i['ActualSourceRenderRelative'];assert sha(ip)==i['ActualSourceRenderSHA256'] and i['ExactCompletePaidMasterRootCount']==884
a=json.loads((D/'ACTUAL_884_INDIVIDUAL_PAID_PLACEMENT_LEDGER.json').read_text());assert i['ActualMasterSourceSHA256']==a['ExactMasterBlendSHA256']
W=2440;H=1160;im=Image.new('RGB',(W,H),'#102A3A');d=ImageDraw.Draw(im)
fd=Path('/usr/share/fonts/truetype/dejavu')
bold=ImageFont.truetype(str(fd/'DejaVuSans-Bold.ttf'),42);med=ImageFont.truetype(str(fd/'DejaVuSans-Bold.ttf'),27);small=ImageFont.truetype(str(fd/'DejaVuSans.ttf'),23)
d.text((34,18),'BUILD AN AQUARIUM  ·  Complete Modern Museum',font=bold,fill='#E9EEE8')
d.text((36,76),'Actual Blender source art · independently paid permanent pieces · not a Roblox Studio screenshot',font=small,fill='#A9CECF')
def paste(p,x,y,w,h):
 src=Image.open(p).convert('RGB');scale=min(w/src.width,h/src.height);src=src.resize((round(src.width*scale),round(src.height*scale)),Image.Resampling.LANCZOS);im.paste(src,(x+(w-src.width)//2,y+(h-src.height)//2))
paste(ep,30,130,870,815);paste(ip,916,112,1496,900)
captions=[((45,964),'Complete modern exterior',med,'#E8EDE6'),((930,1030),'884 paid source pieces · six galleries · expanded glass tunnel',med,'#E8EDE6'),((45,1100),'Optional paid decorations and compatible fish are illustrative source examples, not live player ownership.',small,'#AFD1D2')]
for (x,y),label,font,color in captions:
 box=d.textbbox((x,y),label,font=font);assert box[0]>=0 and box[2]<W and box[3]<H,(label,box,W,H)
 d.text((x,y),label,font=font,fill=color)
out=P/'UnifiedAquarium_Final_Actual_GroupedContact.png';im.save(out,optimize=True)
pp={'ApprovedExteriorActualPNGSource':str(ep.relative_to(A)),'ApprovedExteriorActualPNGSHA256':sha(ep),'ExactExteriorPreInteriorPaletteSourceMasterSHA256':e['ShellSourceSHA256'],'ActualFullColorCutawaySource':str(ip.relative_to(A)),'ActualFullColorCutawayPNGSHA256':sha(ip),'ExactCompletePaidAssemblyMasterSHA256':a['ExactMasterBlendSHA256'],'ActualFinalContactSHA256':sha(out),'ConditionalSpecimenExamplesSeparate':bool(a.get('ConditionalSpecimenExamplesSeparate')),'OptionalPaidExamplesSeparateCount':a['OptionalDecorExamplesSeparateCount'],'NoNativeOrSyntheticScreenshot':True}
(D/'ACTUAL_FINAL_GROUPED_CONTACT_PROOF.json').write_text(json.dumps(pp,indent=2)+'\n')
print(out,sha(out))

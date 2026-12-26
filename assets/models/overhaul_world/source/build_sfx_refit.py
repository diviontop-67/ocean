"""Integrate the original, purpose-authored Tempest Tide SFX candidate.

No external samples, music, verified Roblox IDs, live import, or engine hum.
Each material specialist retains its own deterministic DSP source and exact
mastering. Default: isolated audition, withholding unapproved boss calls.
Only use --include-boss after the chosen aquatic voices are approved; NEVER
point at the shipping audio directory without all applicable user approvals.
"""
from pathlib import Path
import argparse, hashlib, json, math, wave
import numpy as np
import build_mechanics_sfx_refit as mech
import build_reward_sfx_refit as reward
import build_environment_sfx_refit as env
import build_creature_vocals as creature
import build_reward_sfx_pop as pop

SR=48000
RETIRED={'Sub.EngineLoop','Sub.EngineGuppyLoop','Sub.EngineMantaLoop','Sub.EngineTortoiseLoop','Sub.EngineKrakenLoop','Sub.HullCurrentLoop','Sub.Thruster'}
SELECTED_REWARD={'Aquarium.CoinCollect':'TreasureCascadePop','Reward.Discovery':'PearlUnwrapPop','Aquarium.Accreditation':'MedallionPressPop','UI.PanelOpen':'InstrumentPop','UI.PanelClose':'InstrumentPop','UI.Select':'InstrumentPop','UI.Confirm':'InstrumentPop'}
PENDING_BOSS={'Miremaw.TellWarning','Miremaw.DeepSignal'}
CANONICAL=Path(__file__).resolve().parent.parent/'audio'

def pcm(path,q):
    with wave.open(str(path),'wb')as f:f.setnchannels(1);f.setsampwidth(2);f.setframerate(SR);f.writeframes(np.asarray(q,dtype='<i2').tobytes())

def quantize(x):return np.clip(np.rint(np.asarray(x,dtype=float)*32767),-32767,32767).astype('<i2')

def db(a):return round(20*math.log10(max(float(a),1.e-10)),2)

def generate(include_boss=False):
    if include_boss:
        # Select approved module before expensive synthesis; checkpoint has
        # neither rejected boss waveform nor approved replacement on disk.
        try:import build_miremaw_approved
        except ModuleNotFoundError as exc:raise RuntimeError('Approved aquatic boss selection absent; refuse final install')from exc
    # Keep each accepted specialist's own material mastering, not a shared
    # aggressive generic fade that would erase their transient character.
    groups=[('build_mechanics_sfx_refit.py',mech.build(),lambda y,l,p:quantize(mech.normalize(y,p))),('build_reward_sfx_refit.py',reward.build(),lambda y,l,p:quantize(reward.finish(y,p))),('build_environment_sfx_refit.py',env.build(),lambda y,l,p:env.master(y,l,p)),('build_creature_vocals.py',creature.build(),lambda y,l,p:creature.preview_quantize(y,p))]
    out={}
    for source,bank,master in groups:
      for key,(x,loop,peak,purpose)in bank.items():
        if key in RETIRED:raise AssertionError('Retired engine cue in candidate: '+key)
        if key in PENDING_BOSS:continue  # historical animal-like roar is never a fallback
        assert key not in out and x.ndim==1 and np.isfinite(x).all() and len(x)>0
        q=master(x,loop,peak)
        assert q.dtype==np.dtype('<i2') and q[0]==q[-1] and (loop or q[0]==0) and np.max(np.abs(q.astype(np.int32)))<32767
        out[key]=(q,loop,purpose,source)
    # Exactly seven selected tasteful pop cues replace their earlier baseline.
    # Other five reward effects retain the already acceptable original bank.
    selected=pop.build();assert set(selected)==set(SELECTED_REWARD)
    for key,(x,loop,peak,purpose) in selected.items():
        assert key in out and not loop
        out[key]=(quantize(pop.master(x,peak)),False,purpose,'build_reward_sfx_pop.py')
    if include_boss:
      # Fail closed instead of accidentally shipping the explicitly rejected
      # early animal-like bellow by passing a CLI flag. The selected authored
      # aquatic final module must exist and provide exactly the two calls.
      try:import build_miremaw_approved as approved
      except ModuleNotFoundError as exc:raise RuntimeError('No approved aquatic boss selection module; refuse to install rejected voice')from exc
      selected=approved.build()
      assert set(selected)==PENDING_BOSS,'exact two selected aquatic call keys required'
      for k,(x,loop,peak,purpose)in selected.items():
        assert not loop and x.ndim==1 and np.isfinite(x).all()
        out[k]=(approved.master(x,peak),False,purpose,'build_miremaw_approved.py')
    assert len(out)==(78 if include_boss else 76),sorted(out)
    assert sum(l for q,l,p,s in out.values())==11
    return out

def manifest(out,bank,include_boss,runtime_only=False):
    meta={'Version':'1.2','Status':'Selected78CueEffects_LocalSourceOnly' if include_boss else 'SelectionCheckpoint_Incomplete_BossPending','Generator':'source/build_sfx_refit.py','License':'Original procedural sound effects, plus two selected nonmusical NOAA-only US federal public-domain natural whale-call derivatives; exact recording credits, source SHA and edits in source/audio_sources/noaa_whale/PROVENANCE.json. No music in this SFX bank, no NOAA endorsement.','SampleRate':SR,'RetiredCues':sorted(RETIRED),'PendingCues':[] if include_boss else sorted(PENDING_BOSS),'SelectedRewardVariants':SELECTED_REWARD,'AuditionStoredSeparately':runtime_only,'UserAcceptance':{'Direction':'User authorized final selection based on context and judgment','RewardUI':'Selected seven tasteful pop variants; five baseline retained','BossCalls':'User-liked real whale A direction, refined earlier louder assertive shout; distant natural response','Music':'separate exact explicitly approved lower theme'},'Cues':{}}
    for k,(q,loop,purpose,source)in bank.items():
        f=out/(k.replace('.','_')+'.wav');pcm(f,q);x=q.astype(float)/32767
        peak=db(np.max(np.abs(x)));rms=db(np.sqrt(np.mean(x*x)))
        assert abs(np.mean(x))<.00015 and len(q)/SR<= (60 if loop else 8),k
        meta['Cues'][k]={'File':f.name,'Duration':round(len(q)/SR,4),'Loop':loop,'PeakDbFS':peak,'RmsDbFS':rms,'SeamSamples':abs(int(q[0])-int(q[-1])) if loop else None,'Bytes':f.stat().st_size,'SHA256':hashlib.sha256(f.read_bytes()).hexdigest(),'RobloxSoundId':None,'TemplateName':k.replace('.','_'),'Source':'source/'+source,'Purpose':purpose}
        if k in PENDING_BOSS:meta['Cues'][k]['SourceProvenance']='source/audio_sources/noaa_whale/PROVENANCE.json'
    (out/'audio_manifest.json').write_text(json.dumps(meta,indent=2)+'\n');return meta

def audition(out,bank,keys,name,gap=.26,clip_loops=5.0):
    timeline=[];clips=[];cursor=0
    for k in keys:
        q,loop,purpose,source=bank[k];x=q.astype(float)/32767
        if loop:
            x=x[:round(clip_loops*SR)].copy();n=min(round(.08*SR),len(x)//2);x[:n]*=np.linspace(0,1,n);x[-n:]*=np.linspace(1,0,n)
        # Common monitoring gain for this audition only, not runtime gain.
        x*=min(1.85,.70/(np.max(np.abs(x))+1e-12));x[0]=x[-1]=0
        timeline.append({'Cue':k,'StartSeconds':round(cursor/SR,3),'LengthSeconds':round(len(x)/SR,3),'Purpose':purpose});pause=np.zeros(round(gap*SR));clips.extend([x,pause]);cursor+=len(x)+len(pause)
    pcm(out/(name+'.wav'),quantize(np.concatenate(clips)));(out/(name+'_Timeline.json')).write_text(json.dumps(timeline,indent=2)+'\n');return cursor/SR

def main():
    p=argparse.ArgumentParser();p.add_argument('--out',type=Path,required=True);p.add_argument('--include-boss',action='store_true');p.add_argument('--install-approved',action='store_true');p.add_argument('--runtime-only',action='store_true',help='omit redundant previews from the clean asset tree');a=p.parse_args();out=a.out.resolve()
    if out==CANONICAL.resolve() and not (a.include_boss and a.install_approved):raise SystemExit('Refuse shipping path: all cues including approved aquatic voices required')
    out.mkdir(parents=True,exist_ok=True)
    bank=generate(a.include_boss);m=manifest(out,bank,a.include_boss,a.runtime_only)
    if a.runtime_only:
        print(f'Runtime source only: {len(bank)} cues, {sum(r[1]for r in bank.values())} natural loops, {sum(r["Bytes"]for r in m["Cues"].values()):,} bytes; pending {m["PendingCues"]}');return
    # Separate concise meaningful context previews. Never sequence dozens of
    # near-identical pips or present these individual SFX as music.
    d1=audition(out,bank,['Capture.TargetConfirm','Capture.Servo','Capture.Grab','Capture.Secure','Capture.Perfect','Capture.Miss','Capture.WindowExpired'],'Capture_Material_Signatures',gap=.32)
    d2=audition(out,bank,['Ability.SteadyGrip','Ability.FlashSnap','Ability.WideSweep','Ability.AnchorLock'],'Four_Ability_Activations',gap=.48)
    d3=audition(out,bank,['Vehicle.ShieldHit','Vehicle.HullHit','Vehicle.Crash','Vehicle.DockLatch','Cargo.DockUnload','Cargo.Recovered','Cargo.Left'],'Impact_Dock_And_Cargo_Signatures',gap=.36)
    d4=audition(out,bank,['Ambience.Aquarium','Ambience.Freshwater','Ambience.Rootmaze','Ambience.Saltwater','Ambience.DeepGrotto','Event.StormfrontRainLoop'],'Peaceful_Environment_Signatures',gap=.45,clip_loops=4.0)
    d5=audition(out,bank,['UI.Select','UI.PanelOpen','UI.PanelClose','UI.Error','UI.Confirm','Aquarium.CoinCollect','Aquarium.RoomUnlock','Reward.Discovery','Aquarium.RareExhibit','Aquarium.Accreditation'],'Accepted_Reward_UI_Signatures',gap=.30)
    # Keep a complete labelled source review for QA/native import later.
    full=audition(out,bank,list(bank),'TempestTide_V12_SFX_Refit_Audition',gap=.25,clip_loops=2.5)
    print(f'Original local refit candidate: {len(bank)} cues, {sum(r[1]for r in bank.values())} quiet natural event/region loops, {sum(r["Bytes"]for r in m["Cues"].values()):,} bytes. Previews {d1:.2f}/{d2:.2f}/{d3:.2f}/{d4:.2f}/{d5:.2f}s; full {full:.2f}s. Boss pending: {m["PendingCues"]}')

if __name__=='__main__':main()

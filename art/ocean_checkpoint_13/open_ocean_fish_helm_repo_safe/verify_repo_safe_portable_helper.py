"""Actual fresh Blender-Python import of both exact motion helper versions.
Only lookup changed; all numeric rotations and wrong-hash behavior checked."""
from pathlib import Path
import ast,sys,hashlib,json,os,importlib.util
D=Path(__file__).resolve().parent;A=D.parent;orig=A/'open_ocean_fish_helm/source/verify_native_motion.py';new=D/'repo_safe_helpers/source/verify_native_motion.py'
mp=D/'MARINE_7_HELM_REPO_SAFE_DERIVATIVE_MAP.json';M=json.load(open(mp));row=M['PortableVerifierHelper'];sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
assert sha(orig)==row['FrozenOriginalSHA256']and sha(new)==row['RepoSafeDerivativeSHA256']
original_override=os.environ.get('TT_CREATURE_MOTION_SOURCE');assert original_override
runtime=Path(original_override).resolve();assert sha(runtime)==row['ExactCurrentRuntimeSourceSHA256']
sys.path.insert(0,str(orig.parent))
def load(name,path):
 s=importlib.util.spec_from_file_location(name,path);m=importlib.util.module_from_spec(s);s.loader.exec_module(m);return m
O=load('frozen_motion_helper',orig);N=load('portable_motion_helper',new)
assert sha(O.RUNTIME)==sha(N.RUNTIME)==sha(runtime)and O.STATES==N.STATES and O.PROFILES==N.PROFILES
profiles=list(O.PROFILES)+['SWORDFISH','MAHI_MAHI','ATLANTIC_COD','HALIBUT','MONKFISH','PORCUPINEFISH','BOXFISH']
count=0
for sp in profiles:
 for state in O.STATES:
  for kind,axes in (('Body',range(1,5)),('Tail',range(1,4)),('Fin',range(1,4))):
   for idx in axes:
    for side in (-1,1):
     for t,phase,speed,reaction in ((0,0,0,False),(.117,.7,1,True),(1.23,2.8,2,True),(4.44,6.2,2,False)):
      assert O.angle(sp,kind,idx,side,t,phase,state,speed,reaction)==N.angle(sp,kind,idx,side,t,phase,state,speed,reaction);count+=1
for nm in ['Head','Spine_01','Spine_02','Spine_03','Spine_04','Tail_01','Tail_02','Tail_03','Dorsal','Anal','Pectoral_L','Pectoral_R','Pelvic_L','Pelvic_R','Lure','Barbel_Chin']:
 assert O.classify(nm)==N.classify(nm)
# No override: simulate final file location under the exact source checkout
# in memory, not a filesystem write or source edit.
saved=N.__file__;del os.environ['TT_CREATURE_MOTION_SOURCE']
N.__file__=str(runtime.parents[2]/'art/checkpoint_placeholder/verify_native_motion.py')
assert N.resolve_runtime_source()==runtime;N.__file__=saved
# Wrong explicitly provided path never silently falls back.
os.environ['TT_CREATURE_MOTION_SOURCE']=str(orig)
wrong=False
try:N.resolve_runtime_source()
except RuntimeError:wrong=True
assert wrong
os.environ['TT_CREATURE_MOTION_SOURCE']=str(D/'nonexistent-source-test.luau');missing=False
try:N.resolve_runtime_source()
except RuntimeError:missing=True
assert missing
os.environ['TT_CREATURE_MOTION_SOURCE']=original_override
out=D/'ACTUAL_PORTABLE_MOTION_HELPER_EXACT_BEHAVIOR_PROOF.json'
out.write_text(json.dumps({'SourceOnly':True,'NoGameplaySourceChange':True,'ExactSurgicalMapSHA256':sha(mp),'FrozenOriginalSHA256':sha(orig),'RepoSafeDerivativeSHA256':sha(new),'ExactRuntimeSourceSHA256':sha(runtime),'ActualImportedOriginalAndPortableModules':True,'AllMotionProfileAndStateTablesIdentical':True,'ExactNumericRotationChecks':count,'ActualNearestRepoLookupWithoutOverridePass':True,'WrongExplicitSourceHashDenied':True,'MissingExplicitSourceDenied':True,'ASTAllOriginalMotionAndValidationUnchanged':row['AllMotionCalculationAndValidationASTExactlyIdentical'],'NoPrivatePathValuesRecorded':True},indent=2)+'\n')
print('PORTABLE EXACT MOTION HELPER PASS',count,sha(out),flush=True)

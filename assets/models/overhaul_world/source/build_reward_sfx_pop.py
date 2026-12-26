"""Selected original nonmusical reward/UI pop polish. No external samples,
notes, music, new game triggers, or automatic asset install. Pure build()."""
from pathlib import Path
import argparse,json
import numpy as np
import reward_sfx_materials as v
import build_reward_sfx_refit as b
SR=b.SR;T=b.time;mix=b.mix;brush=b.swish

def snap(d,seed,material='ceramic'):
    # Compact physical pressure/contact attack, instead of a pitched beep.
    t=T(d);soft=material=='soft';ceramic=material=='ceramic'
    if ceramic:f,q,a=[839,2141,3871,6727],[.009,.007,.004,.002],[.16,.49,.38,.17]
    elif soft:f,q,a=[231,509,1193,2777],[.021,.016,.011,.005],[.46,.40,.28,.14]
    else:f,q,a=[377,911,1847,3271,5761],[.026,.021,.015,.010,.005],[.45,.49,.39,.22,.13]
    strike=v.body(d,f,q,a,seed,.72 if not soft else .40,.25)
    air=b.band(d,580 if soft else 1000,3400 if soft else 6800,seed+4)*np.exp(-t/(.0045 if ceramic else .009))
    return strike+.32*air*np.sin(np.pi*.5*np.clip(t/.00045,0,1))**2

def build():
    bank={}
    def add(k,x,p,note):bank[k]=(v.diffuse(x,.075),False,p,note)
    add('Aquarium.CoinCollect',mix(.59,[(0,v.coin(.23,5101,.99,.95,.96),.68),(.004,snap(.079,5102,'metal'),.18),
      (.030,v.coin_cascade(.49,5103,7,[.036,.039,.052,.031,.067,.055],1.10),.93),
      (.151,v.glints(.30,5105,7,1900,5800,.061,.11),.28),(.228,v.coin(.35,5106,.78,.95,1.30),.76),
      (.284,v.strike(.20,5107,'tray'),.17)]),-7.2,'TreasureCascadePop: immediate thick clink, compact metallic scatter, clear last coin ring.')
    # Leave the already-actual capture mechanism's initial attack room.
    add('Reward.Discovery',mix(1.11,[(.044,brush(.29,5201,360,3500,1,.09),.20),(.10,b.piston(.27,5202),.15),
      (.190,b.bubble(.16,243,5203),.28),(.197,snap(.086,5204,'metal'),.24),
      (.212,v.glass(.86,5205,'shell'),.94),(.243,v.glints(.76,5206,19,1600,5650,.091,.24),.62),
      (.220,brush(.55,5207,1100,5600,1,.05),.12),(.338,b.bubble(.16,457,5208),.13)]),-6.9,
      'PearlUnwrapPop: short tactile water-pressure reveal, glowing shell resonance and fine shimmer; factual first discovery.')
    add('Aquarium.Accreditation',mix(1.18,[(0,brush(.18,5301,420,2300,1,.06),.16),
      (.092,v.strike(.24,5302,'stamp'),.95),(.097,snap(.105,5303,'soft'),.33),(.119,v.strike(.183,5304,'hardstop'),.32),
      (.227,v.glass(.91,5305,'plate'),.81),(.252,v.glints(.83,5306,14,1700,4800,.098,.19),.54),
      (.297,brush(.63,5307,1050,4900,1,.045),.10)]),-6.65,
      'MedallionPressPop: official embossed stamp, clear latch, lush warm medallion tail; real prestige upgrade only.')
    add('UI.PanelOpen',mix(.181,[(0,brush(.121,5401,410,3600,1,.05),.35),(.060,v.strike(.079,5402,'leather'),.17),
      (.099,snap(.072,5403,'ceramic'),.31),(.102,v.strike(.078,5404,'hardstop'),.34)]),-14.4,
      'InstrumentPop: quiet short guided slide and crisp definite end stop.')
    add('UI.PanelClose',mix(.139,[(0,brush(.086,5501,210,2200,-1,.05),.26),(.057,v.strike(.079,5502,'leather'),.60),
      (.061,snap(.061,5503,'soft'),.21)]),-14.8,'InstrumentPop: dark soft closing stop; differentiates from the open slide.')
    add('UI.Select',mix(.061,[(.001,snap(.052,5601,'ceramic'),.72),(.012,v.strike(.039,5602,'ceramic'),.19)]),-14.65,
      'InstrumentPop: very short dry ceramic detent with satisfying edge, not a pitched chirp.')
    add('UI.Confirm',mix(.289,[(0,v.strike(.13,5701,'hardstop'),.61),(.003,snap(.087,5702,'soft'),.25),
      (.037,v.strike(.11,5703,'ceramic'),.22),(.071,v.glass(.21,5704,'plate'),.34)]),-11.1,
      'InstrumentPop: restrained snap and warm confirmation seal for actual durable non-coin success.')
    return bank

def master(x,level):
    # Mild soft-knee contact rounding; retain authentic decay and headroom.
    u=np.asarray(x,dtype=np.float64)/max(1e-9,float(np.max(abs(x))))
    return b.finish(.65*np.tanh(1.65*u)/np.tanh(1.65)+.35*u,level)

def short_rms(x,ms=25):
    n=round(SR*ms/1000);roll=np.convolve(x*x,np.ones(n)/n,'valid');idx=int(np.argmax(roll))
    return round(b.db(np.sqrt(roll[idx])),2),round((idx+n//2)/SR,4)

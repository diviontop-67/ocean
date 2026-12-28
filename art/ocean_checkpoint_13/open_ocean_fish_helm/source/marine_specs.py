"""Open ocean and marine groundfish visual candidates. All dimensions are
proposed artwork proportions, not live CreatureCatalog or fish value stats.
The profile is a genuine distinct longitudinal station loft for each species.
"""
SPEC={
 'SWORDFISH':dict(key='Fish_Swordfish_A',L=6.7,R=1.50,period=1/1.65,
 profile=[(0,.0025,.0019,.0019),(.055,.005,.003,.003),(.115,.008,.004,.004),(.195,.014,.008,.006),(.245,.030,.030,.021),(.285,.059,.071,.052),(.335,.083,.094,.079),(.415,.092,.102,.096),(.50,.085,.093,.089),(.60,.065,.070,.066),(.70,.039,.043,.040),(.79,.023,.026,.025),(.843,.015,.020,.019)],
 head=.33,eye=(.305,.043,.026),gill=.38,mouth=(.246,.341,-.022),colors=((.105,.17,.24),(.28,.50,.65),(.78,.82,.79)),fin=(.085,.22,.32),finEnd=(.25,.44,.55),iris=(.62,.49,.29),scales=(44,24),scalePower=0.,
 tail=[(.843,.020),(.880,.089),(.963,.178),(1.,.161),(.983,.099),(.932,.041),(.916,.003),(.932,-.043),(.983,-.099),(1.,-.161),(.963,-.178),(.88,-.090),(.843,-.019)],
 fins=[('Dorsal',.38,.62,[(.38,.102),(.404,.194),(.442,.245),(.472,.212),(.509,.151),(.565,.109),(.62,.065)],1),('Dorsal',.711,.805,[(.711,.041),(.745,.078),(.774,.060),(.805,.026)],1),('Anal',.53,.685,[(.53,-.084),(.566,-.135),(.61,-.104),(.685,-.044)],-1),('Anal',.733,.82,[(.733,-.035),(.766,-.062),(.80,-.041),(.82,-.025)],-1)],
 pec=(.395,.073,.176,-.105),pelv=(.51,.0,.0),noPelvic=True,bill=True,wave=(2.8,4.,6.,11.,17.),finamp=8,source='Xiphias gladius; NOAA Fisheries swordfish morphology: long flattened bony bill, dark back / silvery pale belly, tall sickle anterior dorsal, reduced posterior dorsal, broad crescent tail. Open marine pelagic. Original stylized anatomy, no gameplay.'),

 'MAHI_MAHI':dict(key='Fish_MahiMahi_A',L=5.4,R=1.45,period=1/2.,
 profile=[(0,.030,.130,.034),(.022,.054,.172,.060),(.06,.079,.186,.083),(.116,.091,.180,.095),(.19,.093,.161,.103),(.29,.088,.135,.103),(.40,.075,.108,.086),(.52,.057,.080,.064),(.64,.038,.055,.042),(.74,.025,.035,.028),(.837,.014,.019,.017)],
 head=.22,eye=(.107,.067,.030),gill=.238,mouth=(.003,.085,-.026),colors=((.026,.37,.39),(.37,.76,.28),(.99,.78,.28)),fin=(.035,.33,.43),finEnd=(.43,.77,.34),iris=(.79,.63,.16),scales=(42,28),scalePower=0.,
 tail=[(.837,.018),(.88,.079),(.96,.156),(1.,.148),(.975,.084),(.919,.004),(.975,-.084),(1.,-.148),(.96,-.156),(.88,-.079),(.837,-.018)],
 fins=[('Dorsal',.037,.81,[(.037,.178),(.075,.221),(.145,.230),(.23,.207),(.35,.174),(.48,.143),(.60,.109),(.71,.068),(.81,.025)],1),('Anal',.31,.80,[(.31,-.105),(.37,-.16),(.48,-.125),(.61,-.096),(.72,-.056),(.80,-.024)],-1)],
 pec=(.252,.078,.175,-.105),pelv=(.38,.025,.115),wave=(4.,5.5,8.5,14.,20.),finamp=10,source='Coryphaena hippurus; NOAA fisheries brightly colored dorado, adult male square forehead, continuous high dorsal ridge tapering toward deeply forked tail, blue-green back and gold flank with blue spots. Warm open ocean. Original stylized source.'),

 'ATLANTIC_COD':dict(key='Fish_AtlanticCod_A',L=4.7,R=1.12,period=1/1.50,
 profile=[(0,.026,.025,.031),(.024,.057,.059,.055),(.075,.091,.093,.079),(.145,.105,.112,.101),(.24,.112,.121,.114),(.36,.100,.111,.105),(.49,.080,.087,.083),(.59,.061,.066,.061),(.69,.044,.046,.042),(.79,.029,.030,.028),(.85,.018,.022,.020)],
 head=.24,eye=(.115,.049,.032),gill=.252,mouth=(.004,.125,-.028),colors=((.28,.30,.15),(.54,.48,.27),(.86,.80,.60)),fin=(.31,.35,.19),finEnd=(.56,.55,.35),iris=(.69,.57,.29),scales=(39,24),scalePower=0.,
 tail=[(.85,.021),(.897,.066),(.969,.108),(1.,.095),(.995,.042),(.98,.001),(.995,-.043),(1.,-.10),(.968,-.109),(.897,-.067),(.85,-.021)],
 fins=[('Dorsal',.262,.444,[(.262,.121),(.308,.215),(.348,.197),(.40,.150),(.444,.097)],1),('Dorsal',.459,.656,[(.459,.093),(.509,.150),(.56,.137),(.615,.101),(.656,.052)],1),('Dorsal',.674,.823,[(.674,.047),(.717,.095),(.764,.071),(.823,.028)],1),('Anal',.46,.649,[(.46,-.091),(.51,-.141),(.57,-.126),(.649,-.051)],-1),('Anal',.667,.815,[(.667,-.049),(.713,-.09),(.767,-.067),(.815,-.025)],-1)],
 pec=(.265,.075,.150,-.10),pelv=(.19,.040,.115),chin=True,wave=(4.,5.,8.,12.,17.),finamp=8,source='Gadus morhua; NOAA Atlantic cod heavy head/large blunt snout, chin barbel, mottled olive dorsal, pale lateral line and three dorsal/two anal fins. Cold marine demersal. Original low-poly anatomy.'),

 'HALIBUT':dict(key='Fish_Halibut_A',L=5.3,R=1.65,period=1/1.30,
 # Authored in a thin edge-up coordinate section; geometry is then rigidly
 # rotated to its natural horizontal swimming orientation (right eyed side up).
 profile=[(0,.019,.031,.029),(.03,.030,.060,.050),(.085,.042,.095,.089),(.155,.055,.145,.133),(.25,.057,.190,.173),(.36,.050,.220,.201),(.46,.046,.214,.194),(.56,.039,.177,.153),(.66,.027,.114,.102),(.75,.020,.060,.057),(.849,.014,.023,.025)],
 head=.26,eye=(.125,.045,.025),eyeSites=[(.115,.56,.026),(.225,.30,.0245)],gill=.267,mouth=(.004,.118,-.019),colors=((.22,.23,.14),(.43,.38,.22),(.85,.82,.68)),fin=(.28,.30,.17),finEnd=(.58,.49,.30),iris=(.66,.55,.22),scales=(42,26),scalePower=0.,
 tail=[(.849,.023),(.896,.074),(.972,.127),(1.,.115),(.992,.062),(.96,.005),(.992,-.058),(1.,-.115),(.971,-.126),(.897,-.073),(.849,-.024)],
 fins=[('Dorsal',.12,.83,[(.12,.115),(.17,.174),(.25,.228),(.36,.256),(.47,.252),(.57,.215),(.67,.152),(.76,.089),(.83,.029)],1),('Anal',.29,.835,[(.29,-.190),(.37,-.235),(.46,-.234),(.56,-.197),(.67,-.140),(.76,-.086),(.835,-.032)],-1)],
 pec=(.281,.014,.09,-.028),pelv=(.34,.006,.045),flatfish=True,wave=(2.0,3.3,5.5,9.,14.),finamp=10,source='Hippoglossus hippoglossus; NOAA Atlantic halibut right-eyed adult flatfish, large mouth, concave caudal, pale underside and olive-brown eyed side. Genuine horizontal asymmetric eye geometry and long lateral membrane fins. Cold bottom. Original source.'),

 'MONKFISH':dict(key='Fish_Monkfish_A',L=4.4,R=1.48,period=1/1.20,
 profile=[(0,.132,.033,.038),(.025,.158,.044,.046),(.075,.202,.063,.052),(.15,.225,.079,.054),(.23,.203,.092,.056),(.31,.161,.086,.058),(.40,.113,.072,.054),(.50,.086,.061,.045),(.62,.058,.045,.038),(.73,.034,.032,.027),(.84,.018,.018,.019),(.88,.014,.017,.018)],
 head=.31,eye=(.133,.061,.028),gill=.31,mouth=(.004,.135,-.021),colors=((.27,.19,.125),(.49,.34,.22),(.79,.66,.42)),fin=(.34,.22,.13),finEnd=(.67,.47,.23),iris=(.73,.61,.32),scales=(35,22),scalePower=0.,
 tail=[(.88,.018),(.917,.045),(.961,.071),(.988,.068),(1.,.038),(1.,0),(1.,-.037),(.988,-.068),(.961,-.071),(.917,-.047),(.88,-.018)],
 fins=[('Dorsal',.54,.775,[(.54,.054),(.604,.118),(.65,.123),(.713,.079),(.775,.026)],1),('Anal',.64,.84,[(.64,-.037),(.704,-.093),(.77,-.072),(.84,-.02)],-1)],
 pec=(.272,.094,.185,-.08),pelv=(.255,.035,.08),monk=True,wave=(2.5,4.,6.,10.,15.),finamp=12,source='Lophius americanus; NOAA monkfish tadpole-like broad flattened head, large mouth, tapering posterior, normal short flesh lure (not a glowing boss), strong pectoral lobes. Cold marine demersal. Original distinct nonboss.'),

 'PORCUPINEFISH':dict(key='Fish_Porcupinefish_A',L=3.2,R=1.20,period=1/1.60,
 profile=[(0,.035,.033,.035),(.035,.085,.068,.067),(.095,.143,.131,.126),(.19,.192,.190,.173),(.31,.210,.210,.194),(.44,.193,.197,.176),(.55,.152,.156,.144),(.66,.100,.101,.093),(.76,.046,.048,.049),(.85,.018,.021,.020)],
 head=.29,eye=(.141,.072,.043),gill=.30,mouth=(.006,.083,-.012),colors=((.44,.36,.24),(.73,.60,.39),(.90,.83,.68)),fin=(.61,.48,.30),finEnd=(.84,.70,.44),iris=(.78,.58,.17),scales=(34,22),scalePower=0.,
 tail=[(.85,.021),(.892,.075),(.963,.112),(.995,.094),(1.,.048),(1.,.001),(1.,-.048),(.995,-.094),(.963,-.112),(.892,-.075),(.85,-.021)],
 fins=[('Dorsal',.67,.82,[(.67,.091),(.707,.150),(.756,.122),(.82,.030)],1),('Anal',.68,.83,[(.68,-.074),(.732,-.128),(.78,-.089),(.83,-.027)],-1)],
 pec=(.303,.047,.115,-.064),pelv=(.5,0,0),noPelvic=True,porcupine=True,wave=(2.0,3.,4.8,7.5,13.),finamp=15,source='Diodon hystrix; Florida Museum porcupinefish broad head, tan-grey skin with black spots and white belly, short fins and true anchored backward-swept body spines. Relaxed uninflated stylized marine reef fish, not pea puffer. No inflation mechanic.'),

 'BOXFISH':dict(key='Fish_Boxfish_A',L=2.7,R=1.02,period=1/1.55,
 profile=[(0,.023,.026,.023),(.025,.066,.070,.060),(.067,.145,.151,.128),(.115,.183,.182,.161),(.22,.192,.189,.177),(.35,.192,.189,.177),(.48,.189,.184,.170),(.58,.176,.167,.159),(.635,.153,.146,.137),(.68,.096,.093,.085),(.735,.034,.041,.038),(.84,.014,.019,.019)],
 head=.27,eye=(.126,.071,.043),gill=.275,mouth=(.003,.055,-.010),colors=((.79,.50,.052),(.98,.78,.12),(1.,.91,.47)),fin=(.77,.60,.16),finEnd=(.98,.86,.42),iris=(.62,.42,.10),scales=(32,20),scalePower=0.,
 tail=[(.84,.019),(.90,.060),(.964,.101),(.99,.086),(1.,.043),(1.,.002),(1.,-.044),(.99,-.085),(.964,-.101),(.90,-.060),(.84,-.019)],
 fins=[('Dorsal',.65,.82,[(.65,.127),(.685,.165),(.738,.128),(.82,.03)],1),('Anal',.65,.82,[(.65,-.119),(.69,-.151),(.748,-.115),(.82,-.029)],-1)],
 pec=(.285,.054,.12,-.05),pelv=(.5,0,0),noPelvic=True,box=True,wave=(1.5,2.5,4.,7.,12.),finamp=15,source='Ostracion cubicus juvenile yellow boxfish; Australian Museum diagnostic box-shaped bony carapace and bright yellow with distinct black spots. Posterior opposed dorsal/anal, short functional pectoral and caudal, no pelvic. Original warm marine reef fish.'),
}

# Original freshwater starter specialists

Five detached, proposed starter-collection visual families. Player-facing names are deliberately simple: **Glass Catfish**, **Anchor Catfish**, **Hillstream Loach**, **Goldfish**, **Koi**. The artist/visual keys stay distinct and stable. These are not registered game species IDs, not spawn/payout/capture definitions, and not Roblox assets.

| Visual family | Anatomy reference | Distinguishing actual geometry |
|---|---|---|
| Fish_GlassCatfish_A | [Ng & Kottelat 2013](https://pubmed.ncbi.nlm.nih.gov/26131513/), original description of the Thai freshwater *Kryptopterus vitreolus* | Genuinely semi-transparent trunk, long paired maxillary barbels, long ventral fin, actual internal weighted axial tubes, forked tail |
| Fish_DwarfAnchorCatfish_A | [Ng & Kottelat 2007](https://beta.biodiversitylibrary.org/partpdf/80400#page=14), taxonomic Hara revision | Broad flattened head and long triangular paired pectoral fans, actual attached whiskers, mottled chestnut chevrons |
| Fish_HillstreamLoach_A | [Georgia Aquarium](https://www.georgiaaquarium.org/animal/reticulated-hillstream-loach/) reticulated hillstream loach; [Mekong fisheries reference](https://archive.iwlearn.net/mrcmekong.org/download/programmes/fisheries/Loaches_desc.pdf#page=2) | Flattened broad rounded four-fin adhesive-disc silhouette, visible reticulation and fan bands, narrow separate tail |
| Fish_RanchuGoldfish_A | [Scientific Reports, 2022](https://pmc.ncbi.nlm.nih.gov/articles/PMC9675773/) on dorsal-finless and twin-tail ornamental goldfish | Juvenile rounded dorsal-less body, actual divergent twin caudal fans with four physical lobes, red/cream pigment |
| Fish_JuvenileKoi_A | [USGS Koi species profile](https://nas.er.usgs.gov/Queries/FactSheet.aspx?SpeciesID=3294) | Fusiform carp profile, long actual dorsal fin and two short barbels per side, original asymmetrical red/black/cream pigmentation |

No reference pixels, meshes, downloaded textures, or external recordings are used. All profiles, fins, pigments and supplementary anatomy are original procedural art. The project’s prior exact integrated-eye, weighted rig, closed membrane, and numbered runtime-compatible bone algorithms are vendored unchanged in `source/build_creatures.py` (SHA256 `761a4506797774c85fdb32f37c723e3440c33babbc574ba6b84dbf30b0e30eb2`), with new independent profiles and color-only atlas generator. One low-poly skinned mesh per tier, one texture per fish, no normal/ORM/PBR maps. Glass Catfish intentionally uses GLB `BLEND` alpha as a unique visual material. Its native appearance/opacity will require a real import review; Blender reimport does not prove Roblox alpha or texture behavior. No asset IDs are present.

Fifteen actual binary GLBs were independently reimported into clean Blender scenes. Tests cover UV bounds, normalized 1–4 actual skin weights, no degenerate faces, visible shared actual skull-eye topology, seven real clips per tier, 13 actual sampled frames per loop, swept source envelopes, true species-specific physical geometry, and bidirectional near/LOD surface deviation. Artist lengths are proposed presentation units, **not** a promise of future actual game capture mass, capacity or spawn eligibility. All five remain art-only until a separately authorized catalog/authority and native receipt gate verifies true loaded templates, including imported alpha (Glass Catfish). Source test counts: 15 GLBs; 105 actual loop clips; 1,365 sampled poses; maximum 4,908 triangles on one mesh; worst near/far P95 deviation 0.926% of length. Individual native Studio receipt verification is pending.

## Reproduction

From this pack root using Blender 4.3+:

```sh
blender -b -t 1 --python source/build_starter_specialists.py
blender -b -t 1 --python source/verify_starter_specialists.py
blender -b -t 1 --python source/render_starter_specialists_actual.py
python source/label_actual_contact.py
```

The review contact uses actual independently reimported near GLB meshes at equalized presentation scale, deliberately varied viewing angles so distinct shapes are legible. It is not gameplay or a Studio screenshot. Labels simply identify the genuine rendered cells.

# Breakfast Balls portrait generation

## Tour roster

The current eight golfers use [one shared 4 × 2 atlas](../game/assets/portraits/tour-roster.png) for the menu, score display and Blender face materials. This is original, generated artwork for the fictional roster. Ernie Eggs takes his visual cues from Ernie Els. The older first-slot portrait depicted the previous character, Tommy Beatswood.

The built-in ImageGen tool produced the opaque sheet as one static image. The delivered size is 1,774 × 887 pixels. The meshes use landmarks measured on this image. Update the registration in `tools/golfer_heads.py` if the artwork changes.

### Generation prompt

```text
Create ONE high-resolution 2:1 landscape character portrait texture atlas, 3840x1920 if possible. EXACT 4 columns x 2 rows of eight equal, precisely aligned square bust portraits edge-to-edge. For the static illustrated roster of Breakfast Balls, a premium, warm, gently humorous golfing game. No typography. In every square a single adult male golfer, facing camera PERFECTLY straight on at eye level like a registration photo, slightly smiling, ears both equally visible, chin level, eyes open, nose on axis, identical framing and scale. Show complete head with ivory golf cap, all of cap inside frame with a little breathing space above, both ears, neck, collar and top of shoulders, crop at upper chest. Face large and clear, in every tile. All wear the SAME plain cream unbranded curved-bill six-panel baseball golf cap. All backgrounds identical flat dark forest green #153d33 without any objects. No grid lines or borders. No words, numbers, logos or accessories anywhere.

Very high-end near-photorealistic 3D character portraiture with a restrained illustration finish. Aim for a beautifully observed likeness to each named golfer with true human proportions, individual facial structure, lively nuanced eyes, believable age, skin texture, wrinkles, natural hair, highly tactile piqué golf shirts. Frontal even softbox lighting, softly filled shadows, NO deep shadow under the cap, sharp focus on all faces. Warm natural colors. No big cartoon features, no caricature distortion, no glamour retouching or plastic skin.

TOP ROW left to right:
1. Ernie Els, in his early 50s, large broad square face, slightly hooded eyes, light ash blond and greying hair, relaxed smile, clean shaven, golden mustard polo.
2. Scottie Scheffler, thick dark eyebrows, prominent nose, dark curly hair and characteristic close-cut dark beard, salmon pink polo.
3. Rory McIlroy, compact rounded face, dark chocolate brown curls, Irish freckles, distinct gentle confident crooked grin, clean-shaven, powder blue polo.
4. Collin Morikawa, short neat black hair, youthful cheekbones, distinctive broad warm toothy smile, sage green polo.
BOTTOM ROW left to right:
5. Jon Rahm, broad stocky face, short dark hair, dense neatly groomed full black beard, lavender polo.
6. Fred Couples, in his early 60s, tousled wavy silver hair, tanned skin, relaxed charming smile with visible crow's feet and natural age lines, clean-shaven, sand beige polo.
7. Justin Thomas, lean youthful oval face, light sandy brown hair, light stubble, fine defined eyebrows, slight smile, teal polo.
8. Bubba Watson, long narrow angular face and chin, prominent nose, wavy shaggy dark brown hair curling out either side from under his cap, clean-shaven, burnt orange polo.
Make sure these are EIGHT distinct people with the correct shirt colors and cap style, exactly two rows of four square close-ups.
```

## Original portrait references

The earlier individual portraits remain available in the checkout. The current game export excludes them.

Generated with the built-in image tool. These portraits guide matching 3D character traits; they are not photographs or endorsements. The professional inspirations are Tommy Fleetwood, Scottie Scheffler, Rory McIlroy, Collin Morikawa, Jon Rahm, Fred Couples, Justin Thomas and Bubba Watson, respectively.

## golfer-0.png

Use case: stylized-concept. Asset type: Breakfast Balls golf game character portrait and 3D-model visual reference. Create one polished cartoon caricature inspired by professional golfer Tommy Fleetwood, fictional parody name Tommy Beatswood. Defining features: shoulder-length wavy brown hair, full brown beard, slim long face. mustard gold fitted golf polo, plain ivory golf cap, no sponsor logos. Consistent premium animated-film 3D cartoon style, expressive recognizable face, detailed hair, tailored fabric, warm natural studio light. Square bust portrait, entire head and shoulders visible, centered facing front with slight three-quarter turn, generous margin around hat. Solid dark pine green background #173d33. No text, no watermark, no golf club, no additional people. Tasteful friendly exaggeration, not photorealistic.

## golfer-1.png

Use case: stylized-concept. Asset type: Breakfast Balls golf game character portrait and 3D-model visual reference. Create one polished cartoon caricature inspired by professional golfer Scottie Scheffler, fictional parody name Thotty Scheffler. Defining features: short dark curly hair, dark brows, light stubble, broad face. salmon pink fitted golf polo, plain ivory golf cap, no sponsor logos. Consistent premium animated-film 3D cartoon style, expressive recognizable face, detailed hair, tailored fabric, warm natural studio light. Square bust portrait, entire head and shoulders visible, centered facing front with slight three-quarter turn, generous margin around hat. Solid dark pine green background #173d33. No text, no watermark, no golf club, no additional people. Tasteful friendly exaggeration, not photorealistic.

## golfer-2.png

Use case: stylized-concept. Asset type: Breakfast Balls golf game character portrait and 3D-model visual reference. Create one polished cartoon caricature inspired by professional golfer Rory McIlroy, fictional parody name Rory Whacklroy. Defining features: short curly brown hair, clean shaven, compact athletic build. powder blue fitted golf polo, plain ivory golf cap, no sponsor logos. Consistent premium animated-film 3D cartoon style, expressive recognizable face, detailed hair, tailored fabric, warm natural studio light. Square bust portrait, entire head and shoulders visible, centered facing front with slight three-quarter turn, generous margin around hat. Solid dark pine green background #173d33. No text, no watermark, no golf club, no additional people. Tasteful friendly exaggeration, not photorealistic.

## golfer-3.png

Use case: stylized-concept. Asset type: Breakfast Balls golf game character portrait and 3D-model visual reference. Create one polished cartoon caricature inspired by professional golfer Collin Morikawa, fictional parody name Ballin Morikowa. Defining features: short black hair, clean shaven, neat eyebrows, bright smile. sage green fitted golf polo, plain ivory golf cap, no sponsor logos. Consistent premium animated-film 3D cartoon style, expressive recognizable face, detailed hair, tailored fabric, warm natural studio light. Square bust portrait, entire head and shoulders visible, centered facing front with slight three-quarter turn, generous margin around hat. Solid dark pine green background #173d33. No text, no watermark, no golf club, no additional people. Tasteful friendly exaggeration, not photorealistic.

## golfer-4.png

Use case: stylized-concept. Asset type: Breakfast Balls golf game character portrait and 3D-model visual reference. Create one polished cartoon caricature inspired by professional golfer Jon Rahm, fictional parody name Jon Rahmlette. Defining features: dark beard, short dark hair, broad stocky shoulders. muted lavender fitted golf polo, plain ivory golf cap, no sponsor logos. Consistent premium animated-film 3D cartoon style, expressive recognizable face, detailed hair, tailored fabric, warm natural studio light. Square bust portrait, entire head and shoulders visible, centered facing front with slight three-quarter turn, generous margin around hat. Solid dark pine green background #173d33. No text, no watermark, no golf club, no additional people. Tasteful friendly exaggeration, not photorealistic.

## golfer-5.png

Use case: stylized-concept. Asset type: Breakfast Balls golf game character portrait and 3D-model visual reference. Create one polished cartoon caricature inspired by professional golfer Fred Couples, fictional parody name Bready Couples. Defining features: older man, silver hair, mature smile lines, relaxed expression. warm beige fitted golf polo, plain ivory golf cap, no sponsor logos. Consistent premium animated-film 3D cartoon style, expressive recognizable face, detailed hair, tailored fabric, warm natural studio light. Square bust portrait, entire head and shoulders visible, centered facing front with slight three-quarter turn, generous margin around hat. Solid dark pine green background #173d33. No text, no watermark, no golf club, no additional people. Tasteful friendly exaggeration, not photorealistic.

## golfer-6.png

Use case: stylized-concept. Asset type: Breakfast Balls golf game character portrait and 3D-model visual reference. Create one polished cartoon caricature inspired by professional golfer Justin Thomas, fictional parody name Justin Thyme. Defining features: slim face, short light brown hair, clean shaven. teal fitted golf polo, plain ivory golf cap, no sponsor logos. Consistent premium animated-film 3D cartoon style, expressive recognizable face, detailed hair, tailored fabric, warm natural studio light. Square bust portrait, entire head and shoulders visible, centered facing front with slight three-quarter turn, generous margin around hat. Solid dark pine green background #173d33. No text, no watermark, no golf club, no additional people. Tasteful friendly exaggeration, not photorealistic.

## golfer-7.png

Use case: stylized-concept. Asset type: Breakfast Balls golf game character portrait and 3D-model visual reference. Create one polished cartoon caricature inspired by professional golfer Bubba Watson, fictional parody name Bubba Waffles. Defining features: longer narrow face, dark wavy hair, clean shaven. burnt orange fitted golf polo, plain ivory golf cap, no sponsor logos. Consistent premium animated-film 3D cartoon style, expressive recognizable face, detailed hair, tailored fabric, warm natural studio light. Square bust portrait, entire head and shoulders visible, centered facing front with slight three-quarter turn, generous margin around hat. Solid dark pine green background #173d33. No text, no watermark, no golf club, no additional people. Tasteful friendly exaggeration, not photorealistic.

## bengal.png

Bengal Benedict is an original anthropomorphic Bengal tiger golfer. Square, centered 3D cartoon bust with a confident half-smile, orange fur, dark stripes, ivory muzzle and cheek ruffs, amber eyes and rounded ears. Cream visor with an evergreen band, gold piping and an embroidered white magnolia. Deep cherry-red polo. Warm studio light on dark pine green. Keep the ears and visor visible at thumbnail size. No lettering or sponsor marks. The striped head and visor are modeled separately from the eight human complexions in `tools/build_bengal_head.py`.


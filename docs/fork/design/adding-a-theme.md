# Making a theme for NOOP Forge

A theme is one JSON file. It changes colours, surfaces, rings, charts, type and corners on iPhone and Android alike. It
cannot move anything on a page, hide a value or bring code, a picture or a web address. Every key, its default and its
range stand in [`SCHEMA.md`](../../../Packages/StrandDesign/Themes/SCHEMA.md).

## In the app, without a computer

1. Settings, Appearance: open the menu of a theme that is close to yours, then **Duplicate and edit**.
2. Change the colours, the font, the rings and the cards. The preview shows Today, Sleep and Training while you edit.
3. Read the list under **Worth a look**. It names every pair of colours that is hard to read and one that would pass.
4. **Export** the theme and send the file on. Whoever gets it opens it with **Import a theme**.

## As a file, to have it ship with the app

You need Python 3, no Xcode and no Android Studio.

1. Copy `Packages/StrandDesign/Themes/lumen.json` (dark) or `anvil.json` to `<your-id>.json` in the same folder. Set
   `id`, `name` and an `order` no other theme has.
2. Change values. Start with `canvas`, `surface`, the text colours, `accent` and the three scores (`charge` is Recovery,
   `effort` Strain, `rest` Sleep); the optional groups can wait or go.
3. Run the generator. It checks the file, tells you what fails and writes the code for both phones:

   ```bash
   python3 Tools/gen_themes.py
   ```

4. Run the checks:

   ```bash
   cd Tools && python3 -m unittest test_gen_themes test_gen_themes_palette test_gen_themes_roles test_theme_text_colours test_theme_colour_blindness
   ```

5. Open a pull request with the JSON file and the generated files. Add pictures of Today, Sleep, Training, Nutrition and
   Health if you can build the app. If you cannot, say so and we make them.

## What we look at

- **It reads.** Text has a contrast of at least 4.5 to 1 on every surface it stands on. The generator refuses less.
- **The three scores stay apart**, for a colour-blind eye too: a distance of at least 8 in `test_theme_colour_blindness`.
  Two hues of the same lightness fail most often. Making one lighter helps, another hue alone does not.
- **Warnings stay warnings.** A low Recovery, an alert and an estimate look like one in every theme.
- **One idea.** Ground, cards, rings and type belong together. A recoloured copy of a theme we have does not add one.
- **The rings may glow, the rest is calm.**
- **Both appearances**, if `scheme` is `system`. A theme with one appearance says `light` or `dark`.
- **Yours to give.** The palette and the name are your own work or free to use. A font needs the SIL Open Font License
  and its licence file; the bundled families are listed in [`theme-fonts-shortlist.md`](theme-fonts-shortlist.md).
  A theme you contribute is under the repository's [licence](../../../LICENSE), and you are credited in the release notes.

A place behind the pages, as Tarn has it, is code and pictures on both phones and not part of a theme file. Open an issue
first if you have an idea for one.

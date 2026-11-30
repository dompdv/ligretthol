// See the Tailwind configuration guide for advanced usage
// https://tailwindcss.com/docs/configuration

const plugin = require("tailwindcss/plugin")
const fs = require("fs")
const path = require("path")

module.exports = {
  content: [
    "./js/**/*.js",
    "../lib/ligretthol_web.ex",
    "../lib/ligretthol_web/**/*.*ex"
  ],
  theme: {
    extend: {
      colors: {
        brand: "#FD4F00",
      },
      animation: {
        'slot-flash': 'slot-flash 0.6s ease-in-out',
        'slot-flash-fast': 'slot-flash 0.4s ease-in-out',
      },
      keyframes: {
        'slot-flash': {
          '0%': { 
            'box-shadow': '0 0 0 0px rgba(251, 191, 36, 0)',
            'border-color': 'currentColor',
            'background-color': 'currentColor'
          },
          '25%': { 
            'box-shadow': '0 0 0 4px rgba(251, 191, 36, 0.7)',
            'border-color': 'rgb(251, 191, 36)',
            'background-color': 'rgba(251, 191, 36, 0.1)'
          },
          '75%': { 
            'box-shadow': '0 0 0 2px rgba(251, 191, 36, 0.4)',
            'border-color': 'rgb(251, 191, 36)',
            'background-color': 'rgba(251, 191, 36, 0.05)'
          },
          '100%': { 
            'box-shadow': '0 0 0 0px rgba(251, 191, 36, 0)',
            'border-color': 'currentColor',
            'background-color': 'currentColor'
          }
        }
      }
    },
  },
  plugins: [
    require("@tailwindcss/forms"),
    // Allows prefixing tailwind classes with LiveView classes to add rules
    // only when LiveView classes are applied, for example:
    //
    //     <div class="phx-click-loading:animate-ping">
    //
    plugin(({addVariant}) => addVariant("phx-click-loading", [".phx-click-loading&", ".phx-click-loading &"])),
    plugin(({addVariant}) => addVariant("phx-submit-loading", [".phx-submit-loading&", ".phx-submit-loading &"])),
    plugin(({addVariant}) => addVariant("phx-change-loading", [".phx-change-loading&", ".phx-change-loading &"])),

    // Embeds Heroicons (https://heroicons.com) into your app.css bundle
    // See your `CoreComponents.icon/1` for more information.
    //
    plugin(function({matchComponents, theme}) {
      let iconsDir = path.join(__dirname, "../deps/heroicons/optimized")
      let values = {}
      let icons = [
        ["", "/24/outline"],
        ["-solid", "/24/solid"],
        ["-mini", "/20/solid"],
        ["-micro", "/16/solid"]
      ]
      icons.forEach(([suffix, dir]) => {
        fs.readdirSync(path.join(iconsDir, dir)).forEach(file => {
          let name = path.basename(file, ".svg") + suffix
          values[name] = {name, fullPath: path.join(iconsDir, dir, file)}
        })
      })
      matchComponents({
        "hero": ({name, fullPath}) => {
          let content = fs.readFileSync(fullPath).toString().replace(/\r?\n|\r/g, "")
          let size = theme("spacing.6")
          if (name.endsWith("-mini")) {
            size = theme("spacing.5")
          } else if (name.endsWith("-micro")) {
            size = theme("spacing.4")
          }
          return {
            [`--hero-${name}`]: `url('data:image/svg+xml;utf8,${content}')`,
            "-webkit-mask": `var(--hero-${name})`,
            "mask": `var(--hero-${name})`,
            "mask-repeat": "no-repeat",
            "background-color": "currentColor",
            "vertical-align": "middle",
            "display": "inline-block",
            "width": size,
            "height": size
          }
        }
      }, {values})
    })
  ]
}

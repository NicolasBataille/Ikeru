// The two living parts of the page: the lake turns from dawn to night as one
// scrolls, and the characters lose their ink as the days go by.
(() => {
  const still = matchMedia('(prefers-reduced-motion: reduce)')

  const lake = document.querySelector('.lake')
  if (lake) {
    let asked = false
    const turn = () => {
      asked = false
      if (still.matches) return
      const cell = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--lake')) / 478
      const travel = Math.max(0, 1320 * cell - innerWidth)
      const k = Math.min(1, scrollY / Math.max(1, lake.offsetHeight))
      // Whole cells only, or the grain shimmers.
      lake.style.backgroundPositionX = `${-Math.round((travel * k) / cell) * cell}px`
    }
    addEventListener('scroll', () => { if (!asked) { asked = true; requestAnimationFrame(turn) } }, { passive: true })
    addEventListener('resize', turn)
    turn()
  }

  const canvas = document.querySelector('#ink'), slider = document.querySelector('#days'), said = document.querySelector('#said')
  if (!canvas || !slider) return
  // How long each one holds, in days: the « stability » of FSRS.
  const plants = [['あ', 90], ['き', 34], ['ね', 12], ['水', 22], ['山', 60], ['食', 5]]
  const cells = 72, gap = 8
  const fract = v => v - Math.floor(v)
  const noise = (x, y) => fract(52.9829189 * fract(0.06711056 * x + 0.00583715 * y))
  const hash = (x, y, s) => fract(Math.sin(x * 127.1 + y * 311.7 + s * 74.7) * 43758.5453)
  const context = canvas.getContext('2d')

  function shape(character) {
    const box = document.createElement('canvas')
    box.width = box.height = cells
    const pen = box.getContext('2d', { willReadFrequently: true })
    pen.font = `700 ${cells * 0.86}px "Hiragino Mincho ProN", "Noto Serif JP", "Yu Mincho", serif`
    pen.textAlign = 'center'
    pen.textBaseline = 'middle'
    pen.fillText(character, cells / 2, cells / 2 + 2)
    const data = pen.getImageData(0, 0, cells, cells).data
    const on = []
    for (let y = 0; y < cells; y++) for (let x = 0; x < cells; x++) if (data[(y * cells + x) * 4 + 3] > 110) on.push([x, y])
    return on
  }
  const shapes = plants.map(([character]) => shape(character))

  function draw() {
    const across = innerWidth < 640 ? 3 : 6, down = plants.length / across
    canvas.width = across * (cells + gap) - gap
    canvas.height = down * (cells + gap) - gap
    const ink = getComputedStyle(document.documentElement).getPropertyValue('--ink')
    context.fillStyle = ink
    const days = Math.round((slider.value / 100) ** 2.2 * 90)
    let lost = 0
    plants.forEach(([, holds], index) => {
      const remembered = (1 + (19 / 81) * (days / holds)) ** -0.5
      if (remembered < 0.8) lost++
      // Nothing is lost at 97 %, almost all of it at 40 %.
      const strength = Math.max(0.05, Math.min(1, (remembered - 0.4) / 0.57))
      const left = (index % across) * (cells + gap), top = Math.floor(index / across) * (cells + gap)
      for (const [x, y] of shapes[index]) {
        if (noise(x, y) < strength) context.fillRect(left + x, top + y, 1, 1)
        else if (hash(x, y, 1) < 0.16 * (1 - strength)) {
          // A grain that has drifted away, to the right, as in the app.
          const far = (1 - strength) * 26
          const to = [Math.round(x + hash(x, y, 2) * far), Math.round(y + (hash(x, y, 3) - 0.6) * far)]
          if (to[0] < cells && to[1] >= 0 && to[1] < cells) context.fillRect(left + to[0], top + to[1], 1, 1)
        }
      }
    })
    const words = document.documentElement.lang === 'fr'
      ? [days === 0 ? 'Aujourd’hui' : days === 1 ? 'Demain, sans réviser' : `Dans ${days} jours, sans réviser`,
         lost === 0 ? 'tout est net' : lost === 1 ? '1 caractère pâlit' : `${lost} caractères pâlissent`]
      : [days === 0 ? 'Today' : days === 1 ? 'Tomorrow, without reviewing' : `In ${days} days, without reviewing`,
         lost === 0 ? 'all is crisp' : lost === 1 ? '1 character is fading' : `${lost} characters are fading`]
    said.textContent = words.join(document.documentElement.lang === 'fr' ? ' : ' : ': ')
    slider.setAttribute('aria-valuetext', words.join(', '))
  }
  slider.addEventListener('input', draw)
  addEventListener('resize', draw)
  matchMedia('(prefers-color-scheme: dark)').addEventListener('change', draw)
  draw()
})()

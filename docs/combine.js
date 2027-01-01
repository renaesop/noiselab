// Levels are independent contributions measured over the same interval.
// Work relative to the louder source to keep the ratio in [0, 1].
const a = document.querySelector('#level-a')
const b = document.querySelector('#level-b')
const total = document.querySelector('#total')
const gain = document.querySelector('#gain')
const share = document.querySelector('#share-a')

function update() {
  const x = a.valueAsNumber
  const y = b.valueAsNumber
  const ratio = 10 ** (-Math.abs(x - y) / 10)
  const extra = 10 * Math.log10(1 + ratio)
  const fractionA = (x >= y ? 1 : ratio) / (1 + ratio)

  total.textContent = (Math.max(x, y) + extra).toFixed(1) + ' dB'
  gain.textContent = (extra < 0.05 ? '<0.1' : '+' + extra.toFixed(1)) + ' dB'
  share.style.width = (100 * fractionA) + '%'
  for (const [input, fraction] of [[a, fractionA], [b, 1 - fractionA]]) {
    const percent = 100 * fraction
    const display = percent < 0.05 ? '<0.1' : percent > 99.95 ? '>99.9' : percent.toFixed(1)
    document.querySelector('#' + input.id + '-value').textContent = input.value + ' dB'
    document.querySelector('#' + input.id + '-share').textContent = display + '%'
    input.setAttribute('aria-valuetext', input.value + ' dB')
  }
}

for (const input of [a, b]) {
  input.addEventListener('input', update)
  input.disabled = false
}
for (const preset of document.querySelectorAll('[data-levels]')) {
  preset.addEventListener('click', () => {
    const levels = preset.dataset.levels.split(',')
    a.value = levels[0]
    b.value = levels[1]
    update()
  })
  preset.disabled = false
}
update()

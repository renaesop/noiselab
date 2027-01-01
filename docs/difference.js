// An illustrative difference between two readings on the same scale.
const slider = document.querySelector('#reading')
const base = Number(slider.closest('.delta').dataset.base)
const value = document.querySelector('#value')
const delta = document.querySelector('output[for="reading"]')
function showDifference() {
  const difference = slider.valueAsNumber - base
  value.textContent = slider.value
  delta.textContent = (difference > 0 ? '+' : '') + difference + ' dB'
}
slider.addEventListener('input', showDifference)
slider.disabled = false
showDifference()

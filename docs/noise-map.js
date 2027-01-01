// A fictional neighborhood. No coordinates, external tiles, or user data.
const places = [
  {id: 'bedroom', readings: [[36, 62, 28, 10], [29, 72, 19, 9]]},
  {id: 'office',  readings: [[56, 22, 61, 17], [41, 55, 32, 13]]},
  {id: 'cafe',    readings: [[58, 29, 52, 19], [67, 19, 56, 25]]},
  {id: 'street',  readings: [[73, 65, 25, 10], [61, 54, 33, 13]]}
]
const periods = ['morning', 'evening']
const get = id => document.getElementById(id)
let selected = places[2]
let period = 1

function render() {
  periods.forEach((key, i) => get(key).setAttribute('aria-pressed', String(period === i)))
  places.forEach(({id, readings}) => {
    get(id).setAttribute('aria-pressed', String(selected.id === id))
    get(id + '-db').textContent = readings[period][0]
  })
  const [db, ...shares] = selected.readings[period]
  const difference = db - selected.readings[1 - period][0]
  get('place').textContent = get(selected.id + '-name').textContent
  get('weather').textContent = get(periods[period]).dataset.weather
  get('reading').textContent = db + ' dB(A)'
  get('change').textContent = (difference > 0 ? '+' : '−') + Math.abs(difference) + ' dB'
  get('comparison').textContent = get(periods[1 - period]).dataset.compare
  for (const [i, band] of ['low', 'mid', 'high'].entries()) {
    get(band + '-share').textContent = shares[i] + '%'
    get(band + '-bar').setAttribute('width', shares[i])
    get(band + '-bar').setAttribute('x', shares.slice(0, i).reduce((a, b) => a + b, 0))
  }
  periods.forEach((key, i) => {
    get(key + '-value').textContent = selected.readings[i][0] + ' dB(A)'
    get(key + '-row').setAttribute('data-active', String(period === i))
  })
}
for (const place of places) {
  get(place.id).disabled = false
  get(place.id).addEventListener('click', () => { selected = place; render() })
}
periods.forEach((key, i) => {
  get(key).disabled = false
  get(key).addEventListener('click', () => { period = i; render() })
})
render()

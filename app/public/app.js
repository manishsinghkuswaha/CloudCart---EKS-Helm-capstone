const money = value => new Intl.NumberFormat('en-IN', { style: 'currency', currency: 'INR', maximumFractionDigits: 0 }).format(value / 100);
const $ = selector => document.querySelector(selector);
let products = [], category = 'All', cart = {};
try { const saved = JSON.parse(localStorage.getItem('cloudcart-bag') ?? '{}'); if (saved && typeof saved === 'object' && !Array.isArray(saved)) cart = saved; } catch {}
function node(tag, text, className) { const el = document.createElement(tag); if (text !== undefined) el.textContent = text; if (className) el.className = className; return el; }
function persist() { try { localStorage.setItem('cloudcart-bag', JSON.stringify(cart)); } catch {} $('#cart-count').textContent = Object.values(cart).reduce((a, b) => a + b, 0); }
function change(id, delta) { cart[id] = Math.max(0, Math.min(10, (cart[id] ?? 0) + delta)); if (!cart[id]) delete cart[id]; persist(); renderCart(); }
function renderProducts() {
  const grid = $('#products'); grid.replaceChildren();
  for (const p of products.filter(p => category === 'All' || p.category === category)) {
    const card = node('article', undefined, 'product-card'), art = node('div', undefined, `product-art ${p.color}`);
    art.append(node('span', p.category, 'category'), node('span', p.icon, 'product-icon'));
    const add = node('button', '+', 'add'); add.setAttribute('aria-label', `Add ${p.name} to bag`);
    add.onclick = () => { change(p.id, 1); $('#toast').textContent = `${p.name} added to your bag`; $('#toast').classList.add('visible'); setTimeout(() => $('#toast').classList.remove('visible'), 1800); };
    art.append(add); const meta = node('div', undefined, 'product-meta'); meta.append(node('h3', p.name), node('span', money(p.price), 'price'));
    card.append(art, meta, node('p', p.description, 'description')); grid.append(card);
  }
}
function renderCart() {
  const list = $('#cart-items'); list.replaceChildren(); $('#quote').replaceChildren();
  for (const [id, quantity] of Object.entries(cart)) {
    const p = products.find(p => p.id === id); if (!p) continue;
    const row = node('div', undefined, 'cart-row'), detail = node('div', `${p.icon} ${p.name}`); detail.append(node('small', money(p.price)));
    const control = node('div', undefined, 'quantity'), minus = node('button', '−'), plus = node('button', '+'); minus.setAttribute('aria-label', `Remove one ${p.name}`); plus.setAttribute('aria-label', `Add one ${p.name}`); minus.onclick = () => change(id, -1); plus.onclick = () => change(id, 1);
    control.append(minus, node('span', String(quantity)), plus); row.append(detail, control); list.append(row);
  }
  if (!Object.keys(cart).length) list.append(node('p', 'Your bag is waiting for something good.', 'muted'));
  $('#quote-button').disabled = !Object.keys(cart).length;
}
async function refreshInfo() {
  try { const r = await fetch('/api/info'); if (!r.ok) throw new Error(); const info = await r.json(); $('#version').textContent = `v${info.version}`; $('#commit').textContent = `commit ${info.commit.slice(0, 8)}`; $('#pod').textContent = info.pod; document.body.classList.toggle('amber', info.theme === 'amber'); } catch { $('#version').textContent = 'Reconnecting…'; }
}
$('#open-cart').onclick = () => { renderCart(); $('#cart').showModal(); };
$('#close-cart').onclick = () => $('#cart').close();
document.querySelectorAll('[data-category]').forEach(button => button.onclick = () => { category = button.dataset.category; document.querySelectorAll('[data-category]').forEach(b => b.classList.toggle('selected', b === button)); renderProducts(); });
$('#quote-button').onclick = async () => {
  try {
    const r = await fetch('/api/quote', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ items: Object.entries(cart).map(([id, quantity]) => ({ id, quantity })) }) });
    const result = await r.json(); if (!r.ok) throw new Error(result.error);
    const output = $('#quote'); output.replaceChildren();
    for (const [label, amount] of [['Subtotal', result.subtotal], ['Delivery', result.shipping], ['Total', result.total]]) { const row = node('div', undefined, label === 'Total' ? 'quote-line quote-total' : 'quote-line'); row.append(node('span', label), node('span', amount === 0 ? 'Free' : money(amount))); output.append(row); }
  } catch (err) { $('#quote').textContent = err.message || 'Please try again.'; }
};
try { const r = await fetch('/api/products'); if (!r.ok) throw new Error(); products = await r.json(); for (const id of Object.keys(cart)) if (!products.some(p => p.id === id) || !Number.isInteger(cart[id]) || cart[id] < 1 || cart[id] > 10) delete cart[id]; persist(); renderProducts(); } catch { $('#error').textContent = 'The collection is taking a moment. Please refresh.'; }
refreshInfo(); setInterval(refreshInfo, 5000);

const header = document.querySelector('header')
const menu = header.querySelector('.menu')
const setMenu = open => {
  menu.setAttribute('aria-expanded', String(open))
  header.classList.toggle('open',open)
}
menu.addEventListener('click',()=>setMenu(!header.classList.contains('open')))
document.addEventListener('click',e=>{if(!menu.contains(e.target)) setMenu(false)})
document.addEventListener('keydown',e=>{
  if(e.key==='Escape' && header.classList.contains('open')){
    setMenu(false)
    menu.focus()
  }
})

const buttons = [...document.querySelectorAll('.option button')]
for (const button of buttons) {
  button.addEventListener('click',()=>{
    for (const other of buttons) {
      const chosen = button === other
      other.setAttribute('aria-expanded',String(chosen))
      other.nextElementSibling.hidden = !chosen
      document.getElementById(other.getAttribute('aria-controls')).hidden = !chosen
    }
  })
}

const viewer = document.querySelector('dialog')
const image = viewer.querySelector('img')
document.querySelectorAll('[data-zoom]').forEach(button=>{
  button.addEventListener('click',()=>{
    const source = button.querySelector('img')
    image.src = source.src
    image.alt = source.alt
    if(viewer.showModal) viewer.showModal()
    else location.href = source.src
  })
})
viewer.addEventListener('click',e=>{if(e.target===viewer)viewer.close()})

// Marks the chapter that is being read.
const chapters = [...document.querySelectorAll('.chapters a')]
if (chapters.length) {
  const bar = chapters[0].parentElement
  let current
  const mark = ()=>{
    const passed = chapters.filter(link=>document.querySelector(link.hash).getBoundingClientRect().top < innerHeight/3)
    const next = passed.at(-1)
    if (next === current) return
    current?.removeAttribute('aria-current')
    next?.setAttribute('aria-current','true')
    if (next) bar.scrollTo({left:next.offsetLeft - bar.offsetLeft - 20})
    current = next
  }
  addEventListener('scroll',mark,{passive:true})
  mark()
}

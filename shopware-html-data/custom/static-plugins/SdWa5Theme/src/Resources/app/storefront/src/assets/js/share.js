// The entries of the share links that need a script. They are hidden until it has run.

// Jami has no address that shares a page. A phone opens its share sheet, where Jami stands beside the other apps. No
// share sheet of a computer lists Jami, so there a click copies the address and says where to paste it.
const onPhone = () => Boolean(navigator.share) && matchMedia('(pointer: coarse)').matches;

// It refuses when the visitor closes the sheet, which is no error.
function openSheet() {
  navigator.share({ title: document.title, url: location.href }).catch(() => {});
}

// The browser's own dialog shows the address when it does not let the page copy.
function copyAddress(done) {
  navigator.clipboard.writeText(location.href).then(done).catch(() => prompt('', location.href));
}

document.querySelectorAll('.sdwa5-share__jami').forEach(button => {
  button.hidden = false;
  button.addEventListener('click', () => (onPhone() ? openSheet()
    : copyAddress(() => button.parentElement.querySelector('.sdwa5-share__note').showPopover())));
});

// Behind "More". The sheet of a phone is where Instagram stands.
document.querySelectorAll('.sdwa5-share__copy').forEach(button => {
  button.hidden = false;
  button.addEventListener('click', () => copyAddress(() => { button.textContent = button.dataset.done; }));
});
document.querySelectorAll('.sdwa5-share__apps').forEach(button => {
  button.hidden = !onPhone();
  button.addEventListener('click', openSheet);
});

// Shows the French or English section depending on the device language.
const fr = (navigator.language || '').toLowerCase().startsWith('fr');
document.documentElement.lang = fr ? 'fr' : 'en';
document.documentElement.classList.add(fr ? 'lang-fr' : 'lang-en');

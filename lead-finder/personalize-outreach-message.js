const settings = $('Settings').first().json;
const generic = 'আপনার ব্যবসার প্রতিদিনের আয়-ব্যয়ের হিসাব রাখার জন্য আমরা সফটওয়্যার দিয়ে থাকি।';
if (!String(settings.message || '').includes(generic)) {
  throw new Error('Expected category message template is missing');
}
return $input.all().map(item => {
  const prospect = item.json;
  const owner = prospect.category_owner_bn || 'ব্যবসার';
  const accounts = prospect.category_accounts_bn || 'আয়-ব্যয়ের';
  const sentence = `আপনার ${owner} প্রতিদিনের ${accounts} হিসাব রাখার জন্য আমরা সফটওয়্যার দিয়ে থাকি।`;
  return {json: {...prospect, message: settings.message.replace(generic, sentence)}};
});

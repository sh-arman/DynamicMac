const base = import.meta.env.BASE_URL.replace(/\/$/, '');

/** The address of a page or file of this site, which may live in a folder such as /DynamicMac. */
export const at = (path: string) => `${base}/${path.replace(/^\//, '')}`;

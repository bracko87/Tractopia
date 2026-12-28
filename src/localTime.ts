export function formatLocalTime(utc:string):string {
 const date=new Date(utc.includes('T')?utc:utc.replace(' ','T')+'Z');
 if(!Number.isFinite(date.getTime()))return '—';
 return new Intl.DateTimeFormat(undefined,{year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',second:'2-digit',hourCycle:'h23'}).format(date);
}
export const playerTimeZone=Intl.DateTimeFormat().resolvedOptions().timeZone;

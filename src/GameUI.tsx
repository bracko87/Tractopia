import type {ReactNode} from 'react';
export function Panel({title,action,children}:{title:string;action?:ReactNode;children:ReactNode}){return <section className="game-panel"><div className="game-panel-head"><h2>{title}</h2>{action}</div>{children}</section>}
export function Metric({label,value,detail}:{label:string;value:string;detail:string}){return <article className="game-panel"><small>{label}</small><strong>{value}</strong><span>{detail}</span></article>}
export function Status({state}:{state:'pending'|'preview'|'verified'}){return <span className={'system-status system-'+state}>{state==='pending'?'Not connected':state==='preview'?'Preview only':'Verified'}</span>}

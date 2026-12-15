import React from 'react';
/** Controlled child actions call the original StudyRoom onOpen port. */
export default function NavigationActions({onOpen}:{onOpen:(id:string)=>void}){
 return <div>{['a','b','c'].map(id=><button key={id} onClick={()=>onOpen('source-'+id)}>Open source {id.toUpperCase()}</button>)}</div>;
}

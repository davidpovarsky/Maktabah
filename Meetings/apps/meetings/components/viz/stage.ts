import * as T from 'three';
import {OrbitControls} from 'three/addons/controls/OrbitControls.js';
import {SVGRenderer} from 'three/addons/renderers/SVGRenderer.js';
import type {SceneNode} from './scene';

import type {View} from './camera';
const direction={iso:[1,.85,1.35],top:[0,1,.0001],front:[0,0,1],side:[1,0,0]};
export type Preset=keyof typeof direction;
export const kinds=['box','wall','opening','cylinder','plane','path','arrow','measurement','mesh','label','group','extrusion'];

function object(n:SceneNode){
  const root=new T.Group();
  root.name=n.id;
  const points=n.points.map(p=>new T.Vector3().fromArray(p));
  let geometry:T.BufferGeometry;
  switch(n.kind){
    case 'label': case 'group':return root;
    case 'path': case 'measurement': case 'arrow': {
      const material=new T.MeshLambertMaterial();
      const cylinder=new T.CylinderGeometry(.5,.5,1,12);
      for(let i=1;i<points.length;i++){
        const a=points[i-1],b=points[i];
        const length=a.distanceTo(b);
        if(!length)continue;
        const axis=b.clone().sub(a).normalize();
        const segment=new T.Mesh(cylinder,material);
        segment.name='segment';
        segment.position.copy(a).lerp(b,.5);
        segment.quaternion.setFromUnitVectors(new T.Vector3(0,1,0),axis);
        segment.scale.y=length;
        root.add(segment);
        if(n.kind==='arrow'&&i===points.length-1){
          const cone=new T.Mesh(new T.ConeGeometry(.5,1,12),material);
          cone.name='cone';
          cone.quaternion.copy(segment.quaternion);
          cone.userData={length,axis,b};
          root.add(cone);
        }
      }
      if(n.kind==='measurement'){
        for(const point of [points[0],points.at(-1)!]){
          const dot=new T.Mesh(new T.SphereGeometry(1,12,8),material);
          dot.position.copy(point);
          dot.name='dot';
          root.add(dot);
        }
      }
      return root;
    }
    case 'opening': {
      const box=new T.BoxGeometry();
      const material=new T.MeshLambertMaterial();
      for(const sign of [-1,1,0]){
        const piece=new T.Mesh(box,material);
        piece.userData.sign=sign;
        root.add(piece);
      }
      return root;
    }
    case 'mesh':
      geometry=new T.BufferGeometry().setFromPoints(points);
      geometry.setIndex([...n.indices]);
      geometry.computeVertexNormals();
      break;
    case 'extrusion': {
      const shape=new T.Shape(points.map(p=>new T.Vector2(p.x,-p.z)));
      geometry=new T.ExtrudeGeometry(shape,{depth:1,bevelEnabled:false}).translate(0,0,-.5).rotateX(-Math.PI/2);
      break;
    }
    case 'plane': geometry=new T.PlaneGeometry().rotateX(-Math.PI/2);break;
    case 'cylinder': geometry=new T.CylinderGeometry(.5,.5,1,32);break;
    case 'box': case 'wall':geometry=new T.BoxGeometry();break;
    default:return root;
  }
  root.add(new T.Mesh(geometry,new T.MeshLambertMaterial({side:T.DoubleSide})));
  return root;
}

export function stage(container:HTMLElement,nodes:SceneNode[],dark:boolean,pick:(id:string)=>void,changed:(v:View)=>void,lost:()=>void){
  const scene=new T.Scene();
  const camera=new T.PerspectiveCamera(42,1,.01,50000);
  const canvas=document.createElement('canvas');
  const gl=canvas.getContext('webgl2',{antialias:true});
  // Three's software renderer is limited to small scenes.
  if(!gl && nodes.reduce((s,n)=>s+n.indices.length+n.points.length+100,0)>15000)throw Error('GPU required');
  const renderer=gl?new T.WebGLRenderer({canvas,context:gl}):new SVGRenderer();
  const surface=renderer.domElement;
  scene.background=new T.Color(dark?0x19232e:0xf1f5f7);
  const light=new T.DirectionalLight(0xfff5e3,2.1);
  light.position.set(6,10,4);
  scene.add(light,new T.HemisphereLight(0xffffff,0xd5d8f0,1.65));
  const controls=new OrbitControls(camera,surface);
  controls.minDistance=.03;
  controls.maxDistance=30000;
  const model=new T.Group();
  scene.add(model);
  const objects=new Map(nodes.map(n=>[n.id,object(n)]));
  const labels=new Map<string,HTMLElement>();
  container.append(surface);
  for(const n of nodes){
    (n.parentID?objects.get(n.parentID)!:model).add(objects.get(n.id)!);
    if(n.label || n.kind==='label'){
      const label=document.createElement('span');
      label.textContent=n.label||n.id;
      label.dir='auto';
      label.style.cssText='position:absolute;pointer-events:none;transform:translate(-50%,-100%);background:#132230dc;color:white;padding:1px 5px;border-radius:5px;font:14px Heebo,sans-serif;max-width:45%;overflow-wrap:anywhere';
      labels.set(n.id,label);
      container.append(label);
    }
  }
  function visible(obj:T.Object3D|null){
    while(obj){if(!obj.visible)return false;obj=obj.parent}
    return true;
  }
  function draw(){
    renderer.render(scene,camera);
    labels.forEach((label,id)=>{
      const obj=objects.get(id)!;
      const p=obj.getWorldPosition(new T.Vector3()).project(camera);
      label.hidden=!visible(obj)||Math.abs(p.z)>1;
      label.style.left=(p.x+1)*50+'%';
      label.style.top=(1-p.y)*50+'%';
    });
  }
  function update(next:SceneNode[],selected:string){
    for(const n of next){
      const root=objects.get(n.id)!;
      root.position.fromArray(n.position);
      root.quaternion.fromArray(n.rotation);
      root.scale.fromArray(n.scale);
      root.visible=n.visible;
      for(const obj of root.children){
        if(!(obj instanceof T.Mesh||obj instanceof T.Line))continue;
        if(n.kind==='extrusion')obj.scale.y=n.size[1];
        if(['box','wall','plane','cylinder'].includes(n.kind))obj.scale.fromArray(n.size);
        if(n.kind==='opening'){
          const [x,y,z]=n.size,width=Math.min(x,y)*.06,sign=obj.userData.sign;
          obj.scale.set(sign?width:x,sign?y:width,z);
          obj.position.set(sign*(x-width)/2,sign?0:(y-width)/2,0);
        }
        if(['path','arrow','measurement'].includes(n.kind)){
          const thickness=Math.max(.002,Math.min(...n.size)*.05);
          if(obj.name==='segment')obj.scale.set(thickness,obj.scale.y,thickness);
          if(obj.name==='dot')obj.scale.setScalar(thickness);
          if(obj.name==='cone'){
            const {length,b,axis}=obj.userData,height=Math.min(5*thickness,length/3);
            obj.scale.set(3*thickness,height,3*thickness);
            obj.position.copy(b).addScaledVector(axis,-height/2);
          }
        }
        obj.material.color.set(n.id===selected?'#00a9b2':n.color);
        obj.material.opacity=n.opacity;
        obj.material.transparent=n.opacity<1;
        obj.material.depthWrite=n.opacity===1;
      }
    }
    draw();
  }
  function resize(){
    const w=Math.max(1,container.clientWidth),h=Math.max(1,container.clientHeight);
    renderer.setSize(w,h);
    camera.aspect=w/h;
    camera.updateProjectionMatrix();
    draw();
  }
  const view=()=>({position:camera.position.toArray(),target:controls.target.toArray()});
  function set(v:View){
    controls.target.fromArray(v.target);
    camera.position.fromArray(v.position);
    controls.update();
    draw();
  }
  function preset(key:Preset){
    const box=new T.Box3().setFromObject(model);
    const center=box.getCenter(new T.Vector3());
    const distance=Math.max(1,box.getSize(new T.Vector3()).length()*1.45/Math.min(1,camera.aspect));
    set({target:center.toArray(),position:new T.Vector3().fromArray(direction[key]).setLength(distance).add(center).toArray()});
  }
  let start:T.Vector2|undefined;
  function down(e:PointerEvent){start=new T.Vector2(e.clientX,e.clientY)}
  function up(e:PointerEvent){
    if(!start||start.distanceTo(new T.Vector2(e.clientX,e.clientY))>5)return;
    const rect=surface.getBoundingClientRect();
    const ray=new T.Raycaster();
    ray.params.Line.threshold=.05;
    ray.setFromCamera(new T.Vector2(2*(e.clientX-rect.left)/rect.width-1,1-2*(e.clientY-rect.top)/rect.height),camera);
    const hit=ray.intersectObject(model).find(h=>visible(h.object));
    pick(hit?.object.parent?.name??'');
  }
  const change=()=>{draw();changed(view())};
  surface.addEventListener('pointerdown',down as EventListener);
  surface.addEventListener('pointerup',up as EventListener);
  canvas.addEventListener('webglcontextlost',lost);
  const observer=new ResizeObserver(resize);
  observer.observe(container);
  controls.addEventListener('change',change);
  resize();
  update(nodes,'');
  preset('iso');
  return {update,preset,view,set,controls,dispose(){
    observer.disconnect();
    controls.dispose();
    canvas.removeEventListener('webglcontextlost',lost);
    surface.removeEventListener('pointerdown',down as EventListener);
    surface.removeEventListener('pointerup',up as EventListener);
    model.traverse(o=>{if(o instanceof T.Mesh||o instanceof T.Line){o.geometry.dispose();o.material.dispose()}});
    if(renderer instanceof T.WebGLRenderer){renderer.dispose();renderer.forceContextLoss()}
    container.replaceChildren();
  }};
}

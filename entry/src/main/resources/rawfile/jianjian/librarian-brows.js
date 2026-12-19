'use strict';

// 按图集坐标描述左右刘海间的透肤区域，贴图合成和动态眉毛共用同一条轮廓。
const fringeGaps={
  L:[[3907,551],[3927,511],[3947,476],[3967,454],[3969,488],[3981,525],[3995,551]],
  R:[[2913,275],[2931,242],[2942,205],[2946,176],[2963,202],[2981,235],[3012,271]]
};

function gapPath(ctx,points){
  ctx.beginPath();
  ctx.moveTo(...points[0]);
  ctx.bezierCurveTo(...points[1],...points[2],...points[3]);
  ctx.bezierCurveTo(...points[4],...points[5],...points[6]);
  ctx.closePath();
}

// 在刘海网格中定位曲线控制点，转头和发丝摆动时按所在三角形跟随。
function fringeAnchor(model,mesh,[x,y]){
  const {uvs,triangles}=model.runtime.model.meshes;
  const uv=uvs[mesh],indices=triangles[mesh];
  const u=x/4096,v=y/4096;
  let best=-Infinity,anchor;
  for(let i=0;i<indices.length;i+=3){
    const a=2*indices[i],b=2*indices[i+1],c=2*indices[i+2];
    const ax=uv[a]-uv[c],ay=uv[a+1]-uv[c+1];
    const bx=uv[b]-uv[c],by=uv[b+1]-uv[c+1];
    const dx=u-uv[c],dy=v-uv[c+1],area=ax*by-ay*bx;
    const wa=(dx*by-dy*bx)/area,wb=(ax*dy-ay*dx)/area,wc=1-wa-wb;
    const score=Math.min(wa,wb,wc);
    if(score>best){
      best=score;
      anchor=vertices=>[
        vertices[a]*wa+vertices[b]*wb+vertices[c]*wc,
        vertices[a+1]*wa+vertices[b+1]*wb+vertices[c+1]*wc
      ];
    }
    if(score>=0)break;
  }
  return anchor;
}

function animateBrows(view,model,canvas){
  const layer=document.getElementById("brows");
  const ctx=layer.getContext("2d");
  const unit=model.runtime.model.canvas.pixelsPerUnit;
  const masks={};
  for(const side of ["L","R"]){
    model.setTint("ArtMeshEyebrow"+side,[1,1,1,0]);
    const mesh=model.runtime.model.meshes.ids.indexOf("ArtMeshLayer"+side+"5");
    const anchors=fringeGaps[side].map(point=>fringeAnchor(model,mesh,point));
    masks[side]=()=>{
      const vertices=model.runtime.instance.drawableVertices[mesh];
      return anchors.map(at=>model.live.toImage(...at(vertices),canvas.width,canvas.height));
    };
  }

  function center(id){
    const box=model.runtime.drawableBounds(id);
    return model.live.toImage((box.minX+box.maxX)/2,(box.minY+box.maxY)/2,canvas.width,canvas.height);
  }

  // 以眉心为锚点，从靠近鼻梁的眉头向外画，眉尾随发色渐隐。
  function draw(side,direction,roll,scale){
    const [x,y]=center("ArtMeshEyebrow"+side);
    const form=model.getParameter("ParamBrow"+side+"Form");
    const lift=model.getParameter("ParamBrow"+side+"Y");
    const frown=Math.max(0,form),worry=Math.max(0,-form);
    const inner=2+10*frown-8*worry;
    const arch=-8-2*lift+7*frown+3*worry;
    const tail=9-11*frown+7*worry-4*lift;
    const weight=5.4+1.3*frown-0.6*worry;
    ctx.save();
    gapPath(ctx,masks[side]());
    ctx.clip();
    ctx.translate(x,y);
    ctx.rotate(roll);
    ctx.scale(direction*scale,scale);
    ctx.translate(-45-3*frown-2*worry,10+6*lift);
    const ink=ctx.createLinearGradient(0,0,91,0);
    ink.addColorStop(0,"rgba(146,51,55,.26)");
    ink.addColorStop(.18,"rgba(133,42,48,.82)");
    ink.addColorStop(.42,"rgba(103,29,40,.94)");
    ink.addColorStop(.68,"rgba(107,27,39,.67)");
    ink.addColorStop(1,"rgba(115,23,38,.14)");
    ctx.fillStyle=ink;
    ctx.beginPath();
    ctx.moveTo(0,inner);
    ctx.bezierCurveTo(9,inner-6,22,arch,36,arch);
    ctx.bezierCurveTo(58,arch,77,tail-11,91,tail);
    ctx.bezierCurveTo(72,tail-9,56,arch+weight,36,arch+weight);
    ctx.bezierCurveTo(19,arch+weight,4,inner+5,0,inner);
    ctx.fill();
    ctx.restore();
  }

  view.on("frame",()=>{
    if(layer.width!==canvas.width || layer.height!==canvas.height){
      layer.width=canvas.width;
      layer.height=canvas.height;
    }
    ctx.clearRect(0,0,layer.width,layer.height);
    const left=center("ArtMeshEyewhiteL"),right=center("ArtMeshEyewhiteR");
    const roll=Math.atan2(right[1]-left[1],right[0]-left[0]);
    const scale=model.live.framing(canvas.width,canvas.height).k/unit;
    draw("L",-1,roll,scale);
    draw("R",1,roll,scale);
  });
}

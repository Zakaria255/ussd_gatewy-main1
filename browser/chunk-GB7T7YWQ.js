import{b as ce,c as ge,d as ue}from"./chunk-OSX2HAVA.js";import{a as _e,b as he}from"./chunk-4EP35AFS.js";import{a as ve}from"./chunk-3Y53OCTT.js";import{b as fe,c as be}from"./chunk-4IYK3EJJ.js";import{B as pe}from"./chunk-IQFV3EIE.js";import{$ as R,L as se,R as le,Y as me,_ as de,e as oe,h as z}from"./chunk-53CIJ7HI.js";import{$ as u,$b as M,Ea as r,Gb as ae,Hb as X,Ia as J,Ib as B,Jb as ie,Kb as S,Lb as re,Mb as N,Pa as C,Qa as E,W as Z,X as D,Z as w,ab as K,bb as b,cb as m,db as d,dc as A,ea as _,ec as g,fa as h,fb as W,g as $,ga as P,gb as Y,ha as H,hb as ee,i as U,ib as c,ic as F,jb as o,kb as s,kc as V,lb as v,lc as x,ma as k,mb as O,na as q,nb as L,ob as I,sb as y,ub as f,wa as Q,wb as l,xb as te,yb as ne}from"./chunk-XUQOGWE7.js";function Ie(t,i){if(t&1&&(o(0,"mat-option",17),S(1),s()),t&2){let e=i.$implicit;c("value",e),r(),N(" ",e," ")}}function Me(t,i){if(t&1){let e=y();o(0,"mat-form-field",14)(1,"mat-select",16,0),f("selectionChange",function(n){_(e);let p=l(2);return h(p._changePageSize(n.value))}),Y(3,Ie,2,2,"mat-option",17,W),s(),o(5,"div",18),f("click",function(){_(e);let n=ae(2);return h(n.open())}),s()()}if(t&2){let e=l(2);c("appearance",e._formFieldAppearance)("color",e.color),r(),c("value",e.pageSize)("disabled",e.disabled),K("aria-labelledby",e._pageSizeLabelId),c("panelClass",e.selectConfig.panelClass||"")("disableOptionCentering",e.selectConfig.disableOptionCentering),r(2),ee(e._displayedPageSizeOptions)}}function Te(t,i){if(t&1&&(o(0,"div",15),S(1),s()),t&2){let e=l(2);r(),re(e.pageSize)}}function De(t,i){if(t&1&&(o(0,"div",3)(1,"div",13),S(2),s(),m(3,Me,6,7,"mat-form-field",14),m(4,Te,2,1,"div",15),s()),t&2){let e=l();r(),b("id",e._pageSizeLabelId),r(),N(" ",e._intl.itemsPerPageLabel," "),r(),d(e._displayedPageSizeOptions.length>1?3:-1),r(),d(e._displayedPageSizeOptions.length<=1?4:-1)}}function we(t,i){if(t&1){let e=y();o(0,"button",19),f("click",function(){_(e);let n=l();return h(n._buttonClicked(0,n._previousButtonsDisabled()))}),P(),o(1,"svg",8),v(2,"path",20),s()()}if(t&2){let e=l();c("matTooltip",e._intl.firstPageLabel)("matTooltipDisabled",e._previousButtonsDisabled())("disabled",e._previousButtonsDisabled())("tabindex",e._previousButtonsDisabled()?-1:null),b("aria-label",e._intl.firstPageLabel)}}function ke(t,i){if(t&1){let e=y();o(0,"button",21),f("click",function(){_(e);let n=l();return h(n._buttonClicked(n.getNumberOfPages()-1,n._nextButtonsDisabled()))}),P(),o(1,"svg",8),v(2,"path",22),s()()}if(t&2){let e=l();c("matTooltip",e._intl.lastPageLabel)("matTooltipDisabled",e._nextButtonsDisabled())("disabled",e._nextButtonsDisabled())("tabindex",e._nextButtonsDisabled()?-1:null),b("aria-label",e._intl.lastPageLabel)}}var Ee=(()=>{class t{changes=new $;itemsPerPageLabel="Items per page:";nextPageLabel="Next page";previousPageLabel="Previous page";firstPageLabel="First page";lastPageLabel="Last page";getRangeLabel=(e,a,n)=>{if(n==0||a==0)return`0 of ${n}`;n=Math.max(n,0);let p=e*a,T=p<n?Math.min(p+a,n):p+a;return`${p+1} \u2013 ${T} of ${n}`};static \u0275fac=function(a){return new(a||t)};static \u0275prov=Z({token:t,factory:t.\u0275fac,providedIn:"root"})}return t})(),Oe=50;var Le=new w("MAT_PAGINATOR_DEFAULT_OPTIONS"),j=(()=>{class t{_intl=u(Ee);_changeDetectorRef=u(F);_formFieldAppearance;_pageSizeLabelId=u(se).getId("mat-paginator-page-size-label-");_intlChanges;_isInitialized=!1;_initializedStream=new U(1);color;get pageIndex(){return this._pageIndex}set pageIndex(e){this._pageIndex=Math.max(e||0,0),this._changeDetectorRef.markForCheck()}_pageIndex=0;get length(){return this._length}set length(e){this._length=e||0,this._changeDetectorRef.markForCheck()}_length=0;get pageSize(){return this._pageSize}set pageSize(e){this._pageSize=Math.max(e||0,0),this._updateDisplayedPageSizeOptions()}_pageSize;get pageSizeOptions(){return this._pageSizeOptions}set pageSizeOptions(e){this._pageSizeOptions=(e||[]).map(a=>x(a,0)),this._updateDisplayedPageSizeOptions()}_pageSizeOptions=[];hidePageSize=!1;showFirstLastButtons=!1;selectConfig={};disabled=!1;page=new k;_displayedPageSizeOptions;initialized=this._initializedStream;constructor(){let e=this._intl,a=u(Le,{optional:!0});if(this._intlChanges=e.changes.subscribe(()=>this._changeDetectorRef.markForCheck()),a){let{pageSize:n,pageSizeOptions:p,hidePageSize:T,showFirstLastButtons:G}=a;n!=null&&(this._pageSize=n),p!=null&&(this._pageSizeOptions=p),T!=null&&(this.hidePageSize=T),G!=null&&(this.showFirstLastButtons=G)}this._formFieldAppearance=a?.formFieldAppearance||"outline"}ngOnInit(){this._isInitialized=!0,this._updateDisplayedPageSizeOptions(),this._initializedStream.next()}ngOnDestroy(){this._initializedStream.complete(),this._intlChanges.unsubscribe()}nextPage(){this.hasNextPage()&&this._navigate(this.pageIndex+1)}previousPage(){this.hasPreviousPage()&&this._navigate(this.pageIndex-1)}firstPage(){this.hasPreviousPage()&&this._navigate(0)}lastPage(){this.hasNextPage()&&this._navigate(this.getNumberOfPages()-1)}hasPreviousPage(){return this.pageIndex>=1&&this.pageSize!=0}hasNextPage(){let e=this.getNumberOfPages()-1;return this.pageIndex<e&&this.pageSize!=0}getNumberOfPages(){return this.pageSize?Math.ceil(this.length/this.pageSize):0}_changePageSize(e){let a=this.pageIndex*this.pageSize,n=this.pageIndex;this.pageIndex=Math.floor(a/e)||0,this.pageSize=e,this._emitPageEvent(n)}_nextButtonsDisabled(){return this.disabled||!this.hasNextPage()}_previousButtonsDisabled(){return this.disabled||!this.hasPreviousPage()}_updateDisplayedPageSizeOptions(){this._isInitialized&&(this.pageSize||(this._pageSize=this.pageSizeOptions.length!=0?this.pageSizeOptions[0]:Oe),this._displayedPageSizeOptions=this.pageSizeOptions.slice(),this._displayedPageSizeOptions.indexOf(this.pageSize)===-1&&this._displayedPageSizeOptions.push(this.pageSize),this._displayedPageSizeOptions.sort((e,a)=>e-a),this._changeDetectorRef.markForCheck())}_emitPageEvent(e){this.page.emit({previousPageIndex:e,pageIndex:this.pageIndex,pageSize:this.pageSize,length:this.length})}_navigate(e){let a=this.pageIndex;e!==a&&(this.pageIndex=e,this._emitPageEvent(a))}_buttonClicked(e,a){a||this._navigate(e)}static \u0275fac=function(a){return new(a||t)};static \u0275cmp=C({type:t,selectors:[["mat-paginator"]],hostAttrs:["role","group",1,"mat-mdc-paginator"],inputs:{color:"color",pageIndex:[2,"pageIndex","pageIndex",x],length:[2,"length","length",x],pageSize:[2,"pageSize","pageSize",x],pageSizeOptions:"pageSizeOptions",hidePageSize:[2,"hidePageSize","hidePageSize",V],showFirstLastButtons:[2,"showFirstLastButtons","showFirstLastButtons",V],selectConfig:"selectConfig",disabled:[2,"disabled","disabled",V]},outputs:{page:"page"},exportAs:["matPaginator"],decls:14,vars:14,consts:[["selectRef",""],[1,"mat-mdc-paginator-outer-container"],[1,"mat-mdc-paginator-container"],[1,"mat-mdc-paginator-page-size"],[1,"mat-mdc-paginator-range-actions"],["aria-atomic","true","aria-live","polite","role","status",1,"mat-mdc-paginator-range-label"],["matIconButton","","type","button","matTooltipPosition","above","disabledInteractive","",1,"mat-mdc-paginator-navigation-first",3,"matTooltip","matTooltipDisabled","disabled","tabindex"],["matIconButton","","type","button","matTooltipPosition","above","disabledInteractive","",1,"mat-mdc-paginator-navigation-previous",3,"click","matTooltip","matTooltipDisabled","disabled","tabindex"],["viewBox","0 0 24 24","focusable","false","aria-hidden","true",1,"mat-mdc-paginator-icon"],["d","M15.41 7.41L14 6l-6 6 6 6 1.41-1.41L10.83 12z"],["matIconButton","","type","button","matTooltipPosition","above","disabledInteractive","",1,"mat-mdc-paginator-navigation-next",3,"click","matTooltip","matTooltipDisabled","disabled","tabindex"],["d","M10 6L8.59 7.41 13.17 12l-4.58 4.59L10 18l6-6z"],["matIconButton","","type","button","matTooltipPosition","above","disabledInteractive","",1,"mat-mdc-paginator-navigation-last",3,"matTooltip","matTooltipDisabled","disabled","tabindex"],["aria-hidden","true",1,"mat-mdc-paginator-page-size-label"],[1,"mat-mdc-paginator-page-size-select",3,"appearance","color"],[1,"mat-mdc-paginator-page-size-value"],["hideSingleSelectionIndicator","",3,"selectionChange","value","disabled","aria-labelledby","panelClass","disableOptionCentering"],[3,"value"],[1,"mat-mdc-paginator-touch-target",3,"click"],["matIconButton","","type","button","matTooltipPosition","above","disabledInteractive","",1,"mat-mdc-paginator-navigation-first",3,"click","matTooltip","matTooltipDisabled","disabled","tabindex"],["d","M18.41 16.59L13.82 12l4.59-4.59L17 6l-6 6 6 6zM6 6h2v12H6z"],["matIconButton","","type","button","matTooltipPosition","above","disabledInteractive","",1,"mat-mdc-paginator-navigation-last",3,"click","matTooltip","matTooltipDisabled","disabled","tabindex"],["d","M5.59 7.41L10.18 12l-4.59 4.59L7 18l6-6-6-6zM16 6h2v12h-2z"]],template:function(a,n){a&1&&(o(0,"div",1)(1,"div",2),m(2,De,5,4,"div",3),o(3,"div",4)(4,"div",5),S(5),s(),m(6,we,3,5,"button",6),o(7,"button",7),f("click",function(){return n._buttonClicked(n.pageIndex-1,n._previousButtonsDisabled())}),P(),o(8,"svg",8),v(9,"path",9),s()(),H(),o(10,"button",10),f("click",function(){return n._buttonClicked(n.pageIndex+1,n._nextButtonsDisabled())}),P(),o(11,"svg",8),v(12,"path",11),s()(),m(13,ke,3,5,"button",12),s()()()),a&2&&(r(2),d(n.hidePageSize?-1:2),r(3),N(" ",n._intl.getRangeLabel(n.pageIndex,n.pageSize,n.length)," "),r(),d(n.showFirstLastButtons?6:-1),r(),c("matTooltip",n._intl.previousPageLabel)("matTooltipDisabled",n._previousButtonsDisabled())("disabled",n._previousButtonsDisabled())("tabindex",n._previousButtonsDisabled()?-1:null),b("aria-label",n._intl.previousPageLabel),r(3),c("matTooltip",n._intl.nextPageLabel)("matTooltipDisabled",n._nextButtonsDisabled())("disabled",n._nextButtonsDisabled())("tabindex",n._nextButtonsDisabled()?-1:null),b("aria-label",n._intl.nextPageLabel),r(3),d(n.showFirstLastButtons?13:-1))},dependencies:[pe,ge,ce,me,_e],styles:[`.mat-mdc-paginator {
  display: block;
  -moz-osx-font-smoothing: grayscale;
  -webkit-font-smoothing: antialiased;
  color: var(--mat-paginator-container-text-color, var(--mat-sys-on-surface));
  background-color: var(--mat-paginator-container-background-color, var(--mat-sys-surface));
  font-family: var(--mat-paginator-container-text-font, var(--mat-sys-body-small-font));
  line-height: var(--mat-paginator-container-text-line-height, var(--mat-sys-body-small-line-height));
  font-size: var(--mat-paginator-container-text-size, var(--mat-sys-body-small-size));
  font-weight: var(--mat-paginator-container-text-weight, var(--mat-sys-body-small-weight));
  letter-spacing: var(--mat-paginator-container-text-tracking, var(--mat-sys-body-small-tracking));
  --mat-form-field-container-height: var(--mat-paginator-form-field-container-height, 40px);
  --mat-form-field-container-vertical-padding: var(--mat-paginator-form-field-container-vertical-padding, 8px);
}
.mat-mdc-paginator .mat-mdc-select-value {
  font-size: var(--mat-paginator-select-trigger-text-size, var(--mat-sys-body-small-size));
}
.mat-mdc-paginator .mat-mdc-form-field-subscript-wrapper {
  display: none;
}
.mat-mdc-paginator .mat-mdc-select {
  line-height: 1.5;
}

.mat-mdc-paginator-outer-container {
  display: flex;
}

.mat-mdc-paginator-container {
  display: flex;
  align-items: center;
  justify-content: flex-end;
  padding: 0 8px;
  flex-wrap: wrap;
  width: 100%;
  min-height: var(--mat-paginator-container-size, 56px);
}

.mat-mdc-paginator-page-size {
  display: flex;
  align-items: baseline;
  margin-right: 8px;
}
[dir=rtl] .mat-mdc-paginator-page-size {
  margin-right: 0;
  margin-left: 8px;
}

.mat-mdc-paginator-page-size-label {
  margin: 0 4px;
}

.mat-mdc-paginator-page-size-select {
  margin: 0 4px;
  width: var(--mat-paginator-page-size-select-width, 84px);
}

.mat-mdc-paginator-range-label {
  margin: 0 32px 0 24px;
}

.mat-mdc-paginator-range-actions {
  display: flex;
  align-items: center;
}

.mat-mdc-paginator-icon {
  display: inline-block;
  width: 28px;
  fill: var(--mat-paginator-enabled-icon-color, var(--mat-sys-on-surface-variant));
}
.mat-mdc-icon-button[aria-disabled] .mat-mdc-paginator-icon {
  fill: var(--mat-paginator-disabled-icon-color, color-mix(in srgb, var(--mat-sys-on-surface) 38%, transparent));
}
[dir=rtl] .mat-mdc-paginator-icon {
  transform: rotate(180deg);
}

@media (forced-colors: active) {
  .mat-mdc-icon-button[aria-disabled] .mat-mdc-paginator-icon,
  .mat-mdc-paginator-icon {
    fill: currentColor;
  }
  .mat-mdc-paginator-range-actions .mat-mdc-icon-button {
    outline: solid 1px;
  }
  .mat-mdc-paginator-range-actions .mat-mdc-icon-button[aria-disabled] {
    color: GrayText;
  }
}
.mat-mdc-paginator-touch-target {
  display: var(--mat-paginator-touch-target-display, block);
  position: absolute;
  top: 50%;
  left: 50%;
  width: var(--mat-paginator-page-size-select-width, 84px);
  height: var(--mat-paginator-page-size-select-touch-target-height, 48px);
  background-color: transparent;
  transform: translate(-50%, -50%);
  cursor: pointer;
}
`],encapsulation:2,changeDetection:0})}return t})(),xe=(()=>{class t{static \u0275fac=function(a){return new(a||t)};static \u0275mod=E({type:t});static \u0275inj=D({imports:[R,ue,he,j]})}return t})();function Ne(t,i){t&1&&I(0,"div",2)}var Ae=new w("MAT_PROGRESS_BAR_DEFAULT_OPTIONS");var ze=(()=>{class t{_elementRef=u(Q);_ngZone=u(q);_changeDetectorRef=u(F);_renderer=u(J);_cleanupTransitionEnd;constructor(){let e=le(),a=u(Ae,{optional:!0});this._isNoopAnimation=e==="di-disabled",e==="reduced-motion"&&this._elementRef.nativeElement.classList.add("mat-progress-bar-reduced-motion"),a&&(a.color&&(this.color=this._defaultColor=a.color),this.mode=a.mode||this.mode)}_isNoopAnimation;get color(){return this._color||this._defaultColor}set color(e){this._color=e}_color;_defaultColor="primary";get value(){return this._value}set value(e){this._value=Se(e||0),this._changeDetectorRef.markForCheck()}_value=0;get bufferValue(){return this._bufferValue||0}set bufferValue(e){this._bufferValue=Se(e||0),this._changeDetectorRef.markForCheck()}_bufferValue=0;animationEnd=new k;get mode(){return this._mode}set mode(e){this._mode=e,this._changeDetectorRef.markForCheck()}_mode="determinate";ngAfterViewInit(){this._ngZone.runOutsideAngular(()=>{this._cleanupTransitionEnd=this._renderer.listen(this._elementRef.nativeElement,"transitionend",this._transitionendHandler)})}ngOnDestroy(){this._cleanupTransitionEnd?.()}_getPrimaryBarTransform(){return`scaleX(${this._isIndeterminate()?1:this.value/100})`}_getBufferBarFlexBasis(){return`${this.mode==="buffer"?this.bufferValue:100}%`}_isIndeterminate(){return this.mode==="indeterminate"||this.mode==="query"}_transitionendHandler=e=>{this.animationEnd.observers.length===0||!e.target||!e.target.classList.contains("mdc-linear-progress__primary-bar")||(this.mode==="determinate"||this.mode==="buffer")&&this._ngZone.run(()=>this.animationEnd.next({value:this.value}))};static \u0275fac=function(a){return new(a||t)};static \u0275cmp=C({type:t,selectors:[["mat-progress-bar"]],hostAttrs:["role","progressbar","aria-valuemin","0","aria-valuemax","100","tabindex","-1",1,"mat-mdc-progress-bar","mdc-linear-progress"],hostVars:10,hostBindings:function(a,n){a&2&&(b("aria-valuenow",n._isIndeterminate()?null:n.value)("mode",n.mode),ie("mat-"+n.color),B("_mat-animation-noopable",n._isNoopAnimation)("mdc-linear-progress--animation-ready",!n._isNoopAnimation)("mdc-linear-progress--indeterminate",n._isIndeterminate()))},inputs:{color:"color",value:[2,"value","value",x],bufferValue:[2,"bufferValue","bufferValue",x],mode:"mode"},outputs:{animationEnd:"animationEnd"},exportAs:["matProgressBar"],decls:7,vars:5,consts:[["aria-hidden","true",1,"mdc-linear-progress__buffer"],[1,"mdc-linear-progress__buffer-bar"],[1,"mdc-linear-progress__buffer-dots"],["aria-hidden","true",1,"mdc-linear-progress__bar","mdc-linear-progress__primary-bar"],[1,"mdc-linear-progress__bar-inner"],["aria-hidden","true",1,"mdc-linear-progress__bar","mdc-linear-progress__secondary-bar"]],template:function(a,n){a&1&&(O(0,"div",0),I(1,"div",1),m(2,Ne,1,0,"div",2),L(),O(3,"div",3),I(4,"span",4),L(),O(5,"div",5),I(6,"span",4),L()),a&2&&(r(),X("flex-basis",n._getBufferBarFlexBasis()),r(),d(n.mode==="buffer"?2:-1),r(),X("transform",n._getPrimaryBarTransform()))},styles:[`.mat-mdc-progress-bar {
  --mat-progress-bar-animation-multiplier: 1;
  display: block;
  text-align: start;
}
.mat-mdc-progress-bar[mode=query] {
  transform: scaleX(-1);
}
.mat-mdc-progress-bar._mat-animation-noopable .mdc-linear-progress__buffer-dots,
.mat-mdc-progress-bar._mat-animation-noopable .mdc-linear-progress__primary-bar,
.mat-mdc-progress-bar._mat-animation-noopable .mdc-linear-progress__secondary-bar,
.mat-mdc-progress-bar._mat-animation-noopable .mdc-linear-progress__bar-inner.mdc-linear-progress__bar-inner {
  animation: none;
}
.mat-mdc-progress-bar._mat-animation-noopable .mdc-linear-progress__primary-bar,
.mat-mdc-progress-bar._mat-animation-noopable .mdc-linear-progress__buffer-bar {
  transition: transform 1ms;
}

.mat-progress-bar-reduced-motion {
  --mat-progress-bar-animation-multiplier: 2;
}

.mdc-linear-progress {
  position: relative;
  width: 100%;
  transform: translateZ(0);
  outline: 1px solid transparent;
  overflow-x: hidden;
  transition: opacity 250ms 0ms cubic-bezier(0.4, 0, 0.6, 1);
  height: max(var(--mat-progress-bar-track-height, 4px), var(--mat-progress-bar-active-indicator-height, 4px));
}
@media (forced-colors: active) {
  .mdc-linear-progress {
    outline-color: CanvasText;
  }
}

.mdc-linear-progress__bar {
  position: absolute;
  top: 0;
  bottom: 0;
  margin: auto 0;
  width: 100%;
  animation: none;
  transform-origin: top left;
  transition: transform 250ms 0ms cubic-bezier(0.4, 0, 0.6, 1);
  height: var(--mat-progress-bar-active-indicator-height, 4px);
}
.mdc-linear-progress--indeterminate .mdc-linear-progress__bar {
  transition: none;
}
[dir=rtl] .mdc-linear-progress__bar {
  right: 0;
  transform-origin: center right;
}

.mdc-linear-progress__bar-inner {
  display: inline-block;
  position: absolute;
  width: 100%;
  animation: none;
  border-top-style: solid;
  border-color: var(--mat-progress-bar-active-indicator-color, var(--mat-sys-primary));
  border-top-width: var(--mat-progress-bar-active-indicator-height, 4px);
}

.mdc-linear-progress__buffer {
  display: flex;
  position: absolute;
  top: 0;
  bottom: 0;
  margin: auto 0;
  width: 100%;
  overflow: hidden;
  height: var(--mat-progress-bar-track-height, 4px);
  border-radius: var(--mat-progress-bar-track-shape, var(--mat-sys-corner-none));
}

.mdc-linear-progress__buffer-dots {
  background-image: radial-gradient(circle, var(--mat-progress-bar-track-color, var(--mat-sys-surface-variant)) calc(var(--mat-progress-bar-track-height, 4px) / 2), transparent 0);
  background-repeat: repeat-x;
  background-size: calc(calc(var(--mat-progress-bar-track-height, 4px) / 2) * 5);
  background-position: left;
  flex: auto;
  transform: rotate(180deg);
  animation: mdc-linear-progress-buffering calc(250ms * var(--mat-progress-bar-animation-multiplier)) infinite linear;
}
@media (forced-colors: active) {
  .mdc-linear-progress__buffer-dots {
    background-color: ButtonBorder;
  }
}
[dir=rtl] .mdc-linear-progress__buffer-dots {
  animation: mdc-linear-progress-buffering-reverse calc(250ms * var(--mat-progress-bar-animation-multiplier)) infinite linear;
  transform: rotate(0);
}

.mdc-linear-progress__buffer-bar {
  flex: 0 1 100%;
  transition: flex-basis 250ms 0ms cubic-bezier(0.4, 0, 0.6, 1);
  background-color: var(--mat-progress-bar-track-color, var(--mat-sys-surface-variant));
}

.mdc-linear-progress__primary-bar {
  transform: scaleX(0);
}
.mdc-linear-progress--indeterminate .mdc-linear-progress__primary-bar {
  left: -145.166611%;
}
.mdc-linear-progress--indeterminate.mdc-linear-progress--animation-ready .mdc-linear-progress__primary-bar {
  animation: mdc-linear-progress-primary-indeterminate-translate calc(2s * var(--mat-progress-bar-animation-multiplier)) infinite linear;
}
.mdc-linear-progress--indeterminate.mdc-linear-progress--animation-ready .mdc-linear-progress__primary-bar > .mdc-linear-progress__bar-inner {
  animation: mdc-linear-progress-primary-indeterminate-scale calc(2s * var(--mat-progress-bar-animation-multiplier)) infinite linear;
}
[dir=rtl] .mdc-linear-progress.mdc-linear-progress--animation-ready .mdc-linear-progress__primary-bar {
  animation-name: mdc-linear-progress-primary-indeterminate-translate-reverse;
}
[dir=rtl] .mdc-linear-progress.mdc-linear-progress--indeterminate .mdc-linear-progress__primary-bar {
  right: -145.166611%;
  left: auto;
}

.mdc-linear-progress__secondary-bar {
  display: none;
}
.mdc-linear-progress--indeterminate .mdc-linear-progress__secondary-bar {
  left: -54.888891%;
  display: block;
}
.mdc-linear-progress--indeterminate.mdc-linear-progress--animation-ready .mdc-linear-progress__secondary-bar {
  animation: mdc-linear-progress-secondary-indeterminate-translate calc(2s * var(--mat-progress-bar-animation-multiplier)) infinite linear;
}
.mdc-linear-progress--indeterminate.mdc-linear-progress--animation-ready .mdc-linear-progress__secondary-bar > .mdc-linear-progress__bar-inner {
  animation: mdc-linear-progress-secondary-indeterminate-scale calc(2s * var(--mat-progress-bar-animation-multiplier)) infinite linear;
}
[dir=rtl] .mdc-linear-progress.mdc-linear-progress--animation-ready .mdc-linear-progress__secondary-bar {
  animation-name: mdc-linear-progress-secondary-indeterminate-translate-reverse;
}
[dir=rtl] .mdc-linear-progress.mdc-linear-progress--indeterminate .mdc-linear-progress__secondary-bar {
  right: -54.888891%;
  left: auto;
}

@keyframes mdc-linear-progress-buffering {
  from {
    transform: rotate(180deg) translateX(calc(var(--mat-progress-bar-track-height, 4px) * -2.5));
  }
}
@keyframes mdc-linear-progress-primary-indeterminate-translate {
  0% {
    transform: translateX(0);
  }
  20% {
    animation-timing-function: cubic-bezier(0.5, 0, 0.701732, 0.495819);
    transform: translateX(0);
  }
  59.15% {
    animation-timing-function: cubic-bezier(0.302435, 0.381352, 0.55, 0.956352);
    transform: translateX(83.67142%);
  }
  100% {
    transform: translateX(200.611057%);
  }
}
@keyframes mdc-linear-progress-primary-indeterminate-scale {
  0% {
    transform: scaleX(0.08);
  }
  36.65% {
    animation-timing-function: cubic-bezier(0.334731, 0.12482, 0.785844, 1);
    transform: scaleX(0.08);
  }
  69.15% {
    animation-timing-function: cubic-bezier(0.06, 0.11, 0.6, 1);
    transform: scaleX(0.661479);
  }
  100% {
    transform: scaleX(0.08);
  }
}
@keyframes mdc-linear-progress-secondary-indeterminate-translate {
  0% {
    animation-timing-function: cubic-bezier(0.15, 0, 0.515058, 0.409685);
    transform: translateX(0);
  }
  25% {
    animation-timing-function: cubic-bezier(0.31033, 0.284058, 0.8, 0.733712);
    transform: translateX(37.651913%);
  }
  48.35% {
    animation-timing-function: cubic-bezier(0.4, 0.627035, 0.6, 0.902026);
    transform: translateX(84.386165%);
  }
  100% {
    transform: translateX(160.277782%);
  }
}
@keyframes mdc-linear-progress-secondary-indeterminate-scale {
  0% {
    animation-timing-function: cubic-bezier(0.205028, 0.057051, 0.57661, 0.453971);
    transform: scaleX(0.08);
  }
  19.15% {
    animation-timing-function: cubic-bezier(0.152313, 0.196432, 0.648374, 1.004315);
    transform: scaleX(0.457104);
  }
  44.15% {
    animation-timing-function: cubic-bezier(0.257759, -0.003163, 0.211762, 1.38179);
    transform: scaleX(0.72796);
  }
  100% {
    transform: scaleX(0.08);
  }
}
@keyframes mdc-linear-progress-primary-indeterminate-translate-reverse {
  0% {
    transform: translateX(0);
  }
  20% {
    animation-timing-function: cubic-bezier(0.5, 0, 0.701732, 0.495819);
    transform: translateX(0);
  }
  59.15% {
    animation-timing-function: cubic-bezier(0.302435, 0.381352, 0.55, 0.956352);
    transform: translateX(-83.67142%);
  }
  100% {
    transform: translateX(-200.611057%);
  }
}
@keyframes mdc-linear-progress-secondary-indeterminate-translate-reverse {
  0% {
    animation-timing-function: cubic-bezier(0.15, 0, 0.515058, 0.409685);
    transform: translateX(0);
  }
  25% {
    animation-timing-function: cubic-bezier(0.31033, 0.284058, 0.8, 0.733712);
    transform: translateX(-37.651913%);
  }
  48.35% {
    animation-timing-function: cubic-bezier(0.4, 0.627035, 0.6, 0.902026);
    transform: translateX(-84.386165%);
  }
  100% {
    transform: translateX(-160.277782%);
  }
}
@keyframes mdc-linear-progress-buffering-reverse {
  from {
    transform: translateX(-10px);
  }
}
`],encapsulation:2,changeDetection:0})}return t})();function Se(t,i=0,e=100){return Math.max(i,Math.min(e,t))}var Ce=(()=>{class t{static \u0275fac=function(a){return new(a||t)};static \u0275mod=E({type:t});static \u0275inj=D({imports:[oe]})}return t})();var Ve=["*"];function Re(t,i){t&1&&v(0,"mat-progress-bar",1)}function Xe(t,i){if(t&1){let e=y();o(0,"sny-error-state",5),f("retry",function(){_(e);let n=l();return h(n.retry.emit())}),s()}t&2&&c("error",i)}function je(t,i){t&1&&v(0,"sny-skeleton-rows")}function Ge(t,i){if(t&1){let e=y();o(0,"sny-empty-state",6)(1,"button",8),f("click",function(){_(e);let n=l(2);return h(n.clearFilters.emit())}),S(2," Clear filters "),s()()}}function $e(t,i){if(t&1&&v(0,"sny-empty-state",7),t&2){let e=l(2);c("icon",e.emptyIcon())("text",e.emptyText())}}function Ue(t,i){if(t&1&&m(0,Ge,3,0,"sny-empty-state",6)(1,$e,1,2,"sny-empty-state",7),t&2){let e=l();d(e.hasFilters()?0:1)}}function Ze(t,i){if(t&1){let e=y();o(0,"mat-paginator",9),f("page",function(n){_(e);let p=l();return h(p.pageChange.emit(n))}),s()}if(t&2){let e=l();c("length",e.totalItems())("pageIndex",e.pageIndex())("pageSize",e.pageSize())("pageSizeOptions",e.pageSizeOptions),b("aria-label",e.paginatorLabel())}}var Pe=class t{isLoading=g(!1);hasLoaded=g(!1);error=g(null);itemCount=g(0);totalItems=g(0);pageIndex=g(0);pageSize=g(z.defaultPageSize);hasFilters=g(!1);emptyText=g.required();emptyIcon=g("inbox");paginatorLabel=g.required();pageChange=A();retry=A();clearFilters=A();pageSizeOptions=z.pageSizeOptions;hasAnswer=M(()=>this.hasLoaded()&&this.error()===null);isEmpty=M(()=>this.hasAnswer()&&this.totalItems()===0);showsRows=M(()=>this.hasAnswer()&&this.itemCount()>0);showsPaginator=M(()=>this.hasAnswer()&&this.totalItems()>0);static \u0275fac=function(e){return new(e||t)};static \u0275cmp=C({type:t,selectors:[["sny-table-card"]],hostAttrs:[1,"sny-card"],inputs:{isLoading:[1,"isLoading"],hasLoaded:[1,"hasLoaded"],error:[1,"error"],itemCount:[1,"itemCount"],totalItems:[1,"totalItems"],pageIndex:[1,"pageIndex"],pageSize:[1,"pageSize"],hasFilters:[1,"hasFilters"],emptyText:[1,"emptyText"],emptyIcon:[1,"emptyIcon"],paginatorLabel:[1,"paginatorLabel"]},outputs:{pageChange:"pageChange",retry:"retry",clearFilters:"clearFilters"},ngContentSelectors:Ve,decls:8,vars:7,consts:[[1,"progress"],["mode","indeterminate","aria-label","Loading"],[3,"error"],[1,"table-scroll"],["role","group",3,"length","pageIndex","pageSize","pageSizeOptions"],[3,"retry","error"],["icon","filter_alt_off","text","Nothing matches these filters"],[3,"icon","text"],["mat-stroked-button","","type","button",3,"click"],["role","group",3,"page","length","pageIndex","pageSize","pageSizeOptions"]],template:function(e,a){if(e&1&&(te(),o(0,"div",0),m(1,Re,1,0,"mat-progress-bar",1),s(),m(2,Xe,1,1,"sny-error-state",2),m(3,je,1,0,"sny-skeleton-rows"),m(4,Ue,2,1),o(5,"div",3),ne(6),s(),m(7,Ze,1,5,"mat-paginator",4)),e&2){let n;r(),d(a.isLoading()&&a.hasLoaded()?1:-1),r(),d((n=a.error())?2:-1,n),r(),d(!a.hasLoaded()&&a.error()===null?3:-1),r(),d(a.isEmpty()?4:-1),r(),B("is-hidden",!a.showsRows()),r(2),d(a.showsPaginator()?7:-1)}},dependencies:[ve,fe,R,de,xe,j,Ce,ze,be],styles:["[_nghost-%COMP%]{display:block;overflow:hidden}.progress[_ngcontent-%COMP%]{height:4px}.table-scroll[_ngcontent-%COMP%]{overflow-x:auto}.is-hidden[_ngcontent-%COMP%]{display:none}mat-paginator[_ngcontent-%COMP%]{border-top:1px solid var(--sny-outline-variant)}"],changeDetection:0})};function Rt(t,i,e){return{page:qe(t.get("page")),size:Qe(t.get("size")),sort:Je(t.get("sort"),i,e)}}function Xt(t,i){let e={page:null,size:null,sort:null};return t.page>0&&(e.page=t.page),t.size!==z.defaultPageSize&&(e.size=t.size),t.sort!==null&&!Ke(t.sort,i)&&(e.sort=He(t.sort)),e}function He(t){return t===null?null:`${t.field},${t.direction}`}function qe(t){let i=Number(t);return!Number.isInteger(i)||i<0?0:i}function Qe(t){let i=Number(t);return z.pageSizeOptions.includes(i)?i:z.defaultPageSize}function Je(t,i,e){if(t===null)return e;let[a,n]=t.split(",");return!i.includes(a)||n!=="asc"&&n!=="desc"?e:{field:a,direction:n}}function Ke(t,i){return i!==null&&t.field===i.field&&t.direction===i.direction}export{Pe as a,Rt as b,Xt as c,He as d};

import{$ as V,B as dt,G as mt,L as pt,Q as ut,S as z,Y as ft,_ as I,f as rt,g as st,h as ct,ka as q,la as ht,ma as _t,pa as H,ta as bt,u as lt,xa as kt,za as yt}from"./chunk-53CIJ7HI.js";import{$ as r,Ab as at,Bb as F,Cb as N,Ea as m,Fa as j,Ga as Y,Ib as it,Kb as p,Lb as L,Mb as A,Pa as x,Q as W,Ra as C,Ta as J,Ua as tt,W as b,Z as S,a as _,bb as et,cb as E,db as D,ea as M,fa as B,g as u,ia as g,ic as ot,ja as T,jb as l,kb as d,lb as nt,n as G,na as P,ra as X,sb as w,ub as f,wa as $,wb as k}from"./chunk-XUQOGWE7.js";function Bt(a,o){if(a&1){let t=w();l(0,"div",1)(1,"button",2),f("click",function(){M(t);let n=k();return B(n.action())}),p(2),d()()}if(a&2){let t=k();m(2),A(" ",t.data.action," ")}}var Tt=["label"];function Et(a,o){}var Dt=Math.pow(2,31)-1,h=class{_overlayRef;instance;containerInstance;_afterDismissed=new u;_afterOpened=new u;_onAction=new u;_durationTimeoutId;_dismissedByAction=!1;constructor(o,t){this._overlayRef=t,this.containerInstance=o,o._onExit.subscribe(()=>this._finishDismiss())}dismiss(){this._afterDismissed.closed||this.containerInstance.exit(),clearTimeout(this._durationTimeoutId)}dismissWithAction(){this._onAction.closed||(this._dismissedByAction=!0,this._onAction.next(),this._onAction.complete(),this.dismiss()),clearTimeout(this._durationTimeoutId)}closeWithAction(){this.dismissWithAction()}_dismissAfter(o){this._durationTimeoutId=setTimeout(()=>this.dismiss(),Math.min(o,Dt))}_open(){this._afterOpened.closed||(this._afterOpened.next(),this._afterOpened.complete())}_finishDismiss(){this._overlayRef.dispose(),this._onAction.closed||this._onAction.complete(),this._afterDismissed.next({dismissedByAction:this._dismissedByAction}),this._afterDismissed.complete(),this._dismissedByAction=!1}afterDismissed(){return this._afterDismissed}afterOpened(){return this.containerInstance._onEnter}onAction(){return this._onAction}},R=new S("MatSnackBarData"),y=class{politeness="polite";announcementMessage="";viewContainerRef;duration=0;panelClass;direction;data=null;horizontalPosition="center";verticalPosition="bottom"},wt=(()=>{class a{static \u0275fac=function(e){return new(e||a)};static \u0275dir=C({type:a,selectors:[["","matSnackBarLabel",""]],hostAttrs:[1,"mat-mdc-snack-bar-label","mdc-snackbar__label"]})}return a})(),It=(()=>{class a{static \u0275fac=function(e){return new(e||a)};static \u0275dir=C({type:a,selectors:[["","matSnackBarActions",""]],hostAttrs:[1,"mat-mdc-snack-bar-actions","mdc-snackbar__actions"]})}return a})(),Rt=(()=>{class a{static \u0275fac=function(e){return new(e||a)};static \u0275dir=C({type:a,selectors:[["","matSnackBarAction",""]],hostAttrs:[1,"mat-mdc-snack-bar-action","mdc-snackbar__action"]})}return a})(),Ot=(()=>{class a{snackBarRef=r(h);data=r(R);constructor(){}action(){this.snackBarRef.dismissWithAction()}get hasAction(){return!!this.data.action}static \u0275fac=function(e){return new(e||a)};static \u0275cmp=x({type:a,selectors:[["simple-snack-bar"]],hostAttrs:[1,"mat-mdc-simple-snack-bar"],exportAs:["matSnackBar"],decls:3,vars:2,consts:[["matSnackBarLabel",""],["matSnackBarActions",""],["matButton","","matSnackBarAction","",3,"click"]],template:function(e,n){e&1&&(l(0,"div",0),p(1),d(),E(2,Bt,3,1,"div",1)),e&2&&(m(),A(" ",n.data.message,`
`),m(),D(n.hasAction?2:-1))},dependencies:[I,wt,It,Rt],styles:[`.mat-mdc-simple-snack-bar {
  display: flex;
}
.mat-mdc-simple-snack-bar .mat-mdc-snack-bar-label {
  max-height: 50vh;
  overflow: auto;
}
`],encapsulation:2,changeDetection:0})}return a})(),Z="_mat-snack-bar-enter",U="_mat-snack-bar-exit",Pt=(()=>{class a extends _t{_ngZone=r(P);_elementRef=r($);_changeDetectorRef=r(ot);_platform=r(lt);_animationsDisabled=z();snackBarConfig=r(y);_document=r(T);_trackedModals=new Set;_enterFallback;_exitFallback;_injector=r(g);_announceDelay=150;_announceTimeoutId;_destroyed=!1;_portalOutlet;_onAnnounce=new u;_onExit=new u;_onEnter=new u;_animationState="void";_live;_label;_role;_liveElementId=r(pt).getId("mat-snack-bar-container-live-");constructor(){super();let t=this.snackBarConfig;t.politeness==="assertive"&&!t.announcementMessage?this._live="assertive":t.politeness==="off"?this._live="off":this._live="polite",this._platform.FIREFOX&&(this._live==="polite"&&(this._role="status"),this._live==="assertive"&&(this._role="alert"))}attachComponentPortal(t){this._assertNotAttached();let e=this._portalOutlet.attachComponentPortal(t);return this._afterPortalAttached(),e}attachTemplatePortal(t){this._assertNotAttached();let e=this._portalOutlet.attachTemplatePortal(t);return this._afterPortalAttached(),e}attachDomPortal=t=>{this._assertNotAttached();let e=this._portalOutlet.attachDomPortal(t);return this._afterPortalAttached(),e};onAnimationEnd(t){t===U?this._completeExit():t===Z&&(clearTimeout(this._enterFallback),this._ngZone.run(()=>{this._onEnter.next(),this._onEnter.complete()}))}enter(){this._destroyed||(this._animationState="visible",this._changeDetectorRef.markForCheck(),this._changeDetectorRef.detectChanges(),this._screenReaderAnnounce(),this._animationsDisabled?j(()=>{this._ngZone.run(()=>queueMicrotask(()=>this.onAnimationEnd(Z)))},{injector:this._injector}):(clearTimeout(this._enterFallback),this._enterFallback=setTimeout(()=>{this._elementRef.nativeElement.classList.add("mat-snack-bar-fallback-visible"),this.onAnimationEnd(Z)},200)))}exit(){return this._destroyed?G(void 0):(this._ngZone.run(()=>{this._animationState="hidden",this._changeDetectorRef.markForCheck(),this._elementRef.nativeElement.setAttribute("mat-exit",""),clearTimeout(this._announceTimeoutId),this._animationsDisabled?j(()=>{this._ngZone.run(()=>queueMicrotask(()=>this.onAnimationEnd(U)))},{injector:this._injector}):(clearTimeout(this._exitFallback),this._exitFallback=setTimeout(()=>this.onAnimationEnd(U),200))}),this._onExit)}ngOnDestroy(){this._destroyed=!0,this._clearFromModals(),this._completeExit()}_completeExit(){clearTimeout(this._exitFallback),queueMicrotask(()=>{this._onExit.next(),this._onExit.complete()})}_afterPortalAttached(){let t=this._elementRef.nativeElement,e=this.snackBarConfig.panelClass;e&&(Array.isArray(e)?e.forEach(s=>t.classList.add(s)):t.classList.add(e)),this._exposeToModals();let n=this._label.nativeElement,i="mdc-snackbar__label";n.classList.toggle(i,!n.querySelector(`.${i}`))}_exposeToModals(){let t=this._liveElementId,e=this._document.querySelectorAll('body > .cdk-overlay-container [aria-modal="true"]');for(let n=0;n<e.length;n++){let i=e[n],s=i.getAttribute("aria-owns");this._trackedModals.add(i),s?s.indexOf(t)===-1&&i.setAttribute("aria-owns",s+" "+t):i.setAttribute("aria-owns",t)}}_clearFromModals(){this._trackedModals.forEach(t=>{let e=t.getAttribute("aria-owns");if(e){let n=e.replace(this._liveElementId,"").trim();n.length>0?t.setAttribute("aria-owns",n):t.removeAttribute("aria-owns")}}),this._trackedModals.clear()}_assertNotAttached(){this._portalOutlet.hasAttached()}_screenReaderAnnounce(){this._announceTimeoutId||this._ngZone.runOutsideAngular(()=>{this._announceTimeoutId=setTimeout(()=>{if(this._destroyed)return;let t=this._elementRef.nativeElement,e=t.querySelector("[aria-hidden]"),n=t.querySelector("[aria-live]");if(e&&n){let i=null;this._platform.isBrowser&&document.activeElement instanceof HTMLElement&&e.contains(document.activeElement)&&(i=document.activeElement),e.removeAttribute("aria-hidden"),n.appendChild(e),i?.focus(),this._onAnnounce.next(),this._onAnnounce.complete()}},this._announceDelay)})}static \u0275fac=function(e){return new(e||a)};static \u0275cmp=x({type:a,selectors:[["mat-snack-bar-container"]],viewQuery:function(e,n){if(e&1&&at(H,7)(Tt,7),e&2){let i;F(i=N())&&(n._portalOutlet=i.first),F(i=N())&&(n._label=i.first)}},hostAttrs:[1,"mdc-snackbar","mat-mdc-snack-bar-container"],hostVars:6,hostBindings:function(e,n){e&1&&f("animationend",function(s){return n.onAnimationEnd(s.animationName)})("animationcancel",function(s){return n.onAnimationEnd(s.animationName)}),e&2&&it("mat-snack-bar-container-enter",n._animationState==="visible")("mat-snack-bar-container-exit",n._animationState==="hidden")("mat-snack-bar-container-animations-enabled",!n._animationsDisabled)},features:[J],decls:6,vars:3,consts:[["label",""],[1,"mdc-snackbar__surface","mat-mdc-snackbar-surface"],[1,"mat-mdc-snack-bar-label"],["aria-hidden","true"],["cdkPortalOutlet",""]],template:function(e,n){e&1&&(l(0,"div",1)(1,"div",2,0)(3,"div",3),tt(4,Et,0,0,"ng-template",4),d(),nt(5,"div"),d()()),e&2&&(m(5),et("aria-live",n._live)("role",n._role)("id",n._liveElementId))},dependencies:[H],styles:[`@keyframes _mat-snack-bar-enter {
  from {
    transform: scale(0.8);
    opacity: 0;
  }
  to {
    transform: scale(1);
    opacity: 1;
  }
}
@keyframes _mat-snack-bar-exit {
  from {
    opacity: 1;
  }
  to {
    opacity: 0;
  }
}
.mat-mdc-snack-bar-container {
  display: flex;
  align-items: center;
  justify-content: center;
  box-sizing: border-box;
  -webkit-tap-highlight-color: rgba(0, 0, 0, 0);
  margin: 8px;
}
.mat-mdc-snack-bar-handset .mat-mdc-snack-bar-container {
  width: 100vw;
}

.mat-snack-bar-container-animations-enabled {
  opacity: 0;
}
.mat-snack-bar-container-animations-enabled.mat-snack-bar-fallback-visible {
  opacity: 1;
}
.mat-snack-bar-container-animations-enabled.mat-snack-bar-container-enter {
  animation: _mat-snack-bar-enter 150ms cubic-bezier(0, 0, 0.2, 1) forwards;
}
.mat-snack-bar-container-animations-enabled.mat-snack-bar-container-exit {
  animation: _mat-snack-bar-exit 75ms cubic-bezier(0.4, 0, 1, 1) forwards;
}

.mat-mdc-snackbar-surface {
  box-shadow: 0px 3px 5px -1px rgba(0, 0, 0, 0.2), 0px 6px 10px 0px rgba(0, 0, 0, 0.14), 0px 1px 18px 0px rgba(0, 0, 0, 0.12);
  display: flex;
  align-items: center;
  justify-content: flex-start;
  box-sizing: border-box;
  padding-left: 0;
  padding-right: 8px;
}
[dir=rtl] .mat-mdc-snackbar-surface {
  padding-right: 0;
  padding-left: 8px;
}
.mat-mdc-snack-bar-container .mat-mdc-snackbar-surface {
  min-width: 344px;
  max-width: 672px;
}
.mat-mdc-snack-bar-handset .mat-mdc-snackbar-surface {
  width: 100%;
  min-width: 0;
}
@media (forced-colors: active) {
  .mat-mdc-snackbar-surface {
    outline: solid 1px;
  }
}
.mat-mdc-snack-bar-container .mat-mdc-snackbar-surface {
  color: var(--mat-snack-bar-supporting-text-color, var(--mat-sys-inverse-on-surface));
  border-radius: var(--mat-snack-bar-container-shape, var(--mat-sys-corner-extra-small));
  background-color: var(--mat-snack-bar-container-color, var(--mat-sys-inverse-surface));
}

.mdc-snackbar__label {
  width: 100%;
  flex-grow: 1;
  box-sizing: border-box;
  margin: 0;
  padding: 14px 8px 14px 16px;
}
[dir=rtl] .mdc-snackbar__label {
  padding-left: 8px;
  padding-right: 16px;
}
.mat-mdc-snack-bar-container .mdc-snackbar__label {
  font-family: var(--mat-snack-bar-supporting-text-font, var(--mat-sys-body-medium-font));
  font-size: var(--mat-snack-bar-supporting-text-size, var(--mat-sys-body-medium-size));
  font-weight: var(--mat-snack-bar-supporting-text-weight, var(--mat-sys-body-medium-weight));
  line-height: var(--mat-snack-bar-supporting-text-line-height, var(--mat-sys-body-medium-line-height));
}

.mat-mdc-snack-bar-actions {
  display: flex;
  flex-shrink: 0;
  align-items: center;
  box-sizing: border-box;
}

.mat-mdc-snack-bar-handset,
.mat-mdc-snack-bar-container,
.mat-mdc-snack-bar-label {
  flex: 1 1 auto;
}

.mat-mdc-snack-bar-container .mat-mdc-button.mat-mdc-snack-bar-action:not(:disabled).mat-unthemed {
  color: var(--mat-snack-bar-button-color, var(--mat-sys-inverse-primary));
}
.mat-mdc-snack-bar-container .mat-mdc-button.mat-mdc-snack-bar-action:not(:disabled) {
  --mat-button-text-state-layer-color: currentColor;
  --mat-button-text-ripple-color: currentColor;
}
.mat-mdc-snack-bar-container .mat-mdc-button.mat-mdc-snack-bar-action:not(:disabled) .mat-ripple-element {
  opacity: 0.1;
}
`],encapsulation:2})}return a})(),jt=new S("mat-snack-bar-default-options",{providedIn:"root",factory:()=>new y}),vt=(()=>{class a{_live=r(mt);_injector=r(g);_breakpointObserver=r(dt);_parentSnackBar=r(a,{optional:!0,skipSelf:!0});_defaultConfig=r(jt);_animationsDisabled=z();_snackBarRefAtThisLevel=null;simpleSnackBarComponent=Ot;snackBarContainerComponent=Pt;handsetCssClass="mat-mdc-snack-bar-handset";get _openedSnackBarRef(){let t=this._parentSnackBar;return t?t._openedSnackBarRef:this._snackBarRefAtThisLevel}set _openedSnackBarRef(t){this._parentSnackBar?this._parentSnackBar._openedSnackBarRef=t:this._snackBarRefAtThisLevel=t}constructor(){}openFromComponent(t,e){return this._attach(t,e)}openFromTemplate(t,e){return this._attach(t,e)}open(t,e="",n){let i=_(_({},this._defaultConfig),n);return i.data={message:t,action:e},i.announcementMessage===t&&(i.announcementMessage=void 0),this.openFromComponent(this.simpleSnackBarComponent,i)}dismiss(){this._openedSnackBarRef&&this._openedSnackBarRef.dismiss()}ngOnDestroy(){this._snackBarRefAtThisLevel&&this._snackBarRefAtThisLevel.dismiss()}_attachSnackBarContainer(t,e){let n=e&&e.viewContainerRef&&e.viewContainerRef.injector,i=g.create({parent:n||this._injector,providers:[{provide:y,useValue:e}]}),s=new q(this.snackBarContainerComponent,e.viewContainerRef,i),c=t.attach(s);return c.instance.snackBarConfig=e,c.instance}_attach(t,e){let n=_(_(_({},new y),this._defaultConfig),e),i=this._createOverlay(n),s=this._attachSnackBarContainer(i,n),c=new h(s,i);if(t instanceof Y){let v=new ht(t,null,{$implicit:n.data,snackBarRef:c});c.instance=s.attachTemplatePortal(v)}else{let v=this._createInjector(n,c),Ct=new q(t,void 0,v),At=s.attachComponentPortal(Ct);c.instance=At.instance}return this._breakpointObserver.observe(ut.HandsetPortrait).pipe(W(i.detachments())).subscribe(v=>{i.overlayElement.classList.toggle(this.handsetCssClass,v.matches)}),n.announcementMessage&&s._onAnnounce.subscribe(()=>{this._live.announce(n.announcementMessage,n.politeness)}),this._animateSnackBar(c,n),this._openedSnackBarRef=c,this._openedSnackBarRef}_animateSnackBar(t,e){t.afterDismissed().subscribe(()=>{this._openedSnackBarRef==t&&(this._openedSnackBarRef=null),e.announcementMessage&&this._live.clear()}),e.duration&&e.duration>0&&t.afterOpened().subscribe(()=>t._dismissAfter(e.duration)),this._openedSnackBarRef?(this._openedSnackBarRef.afterDismissed().subscribe(()=>{t.containerInstance.enter()}),this._openedSnackBarRef.dismiss()):t.containerInstance.enter()}_createOverlay(t){let e=new bt;e.direction=t.direction;let n=kt(this._injector),i=t.direction==="rtl",s=t.horizontalPosition==="left"||t.horizontalPosition==="start"&&!i||t.horizontalPosition==="end"&&i,c=!s&&t.horizontalPosition!=="center";return s?n.left("0"):c?n.right("0"):n.centerHorizontally(),t.verticalPosition==="top"?n.top("0"):n.bottom("0"),e.positionStrategy=n,e.disableAnimations=this._animationsDisabled,yt(this._injector,e)}_createInjector(t,e){let n=t&&t.viewContainerRef&&t.viewContainerRef.injector;return g.create({parent:n||this._injector,providers:[{provide:h,useValue:e},{provide:R,useValue:t.data}]})}static \u0275fac=function(e){return new(e||a)};static \u0275prov=b({token:a,factory:a.\u0275fac,providedIn:"root"})}return a})();var Q=class{_document;_textarea;constructor(o,t){this._document=t;let e=this._textarea=this._document.createElement("textarea"),n=e.style;n.position="fixed",n.top=n.opacity="0",n.left="-999em",e.setAttribute("aria-hidden","true"),e.value=o,e.readOnly=!0,(this._document.fullscreenElement||this._document.body).appendChild(e)}copy(){let o=this._textarea,t=!1;try{if(o){let e=this._document.activeElement;o.select(),o.setSelectionRange(0,o.value.length),t=this._document.execCommand("copy"),e&&e.focus()}}catch{}return t}destroy(){let o=this._textarea;o&&(o.remove(),this._textarea=void 0)}},gt=(()=>{class a{_document=r(T);constructor(){}copy(t){let e=this.beginCopy(t),n=e.copy();return e.destroy(),n}beginCopy(t){return new Q(t,this._document)}static \u0275fac=function(e){return new(e||a)};static \u0275prov=b({token:a,factory:a.\u0275fac,providedIn:"root"})}return a})();function Ft(a,o){if(a&1){let t=w();l(0,"button",6),f("click",function(){M(t);let n=k();return B(n.copyTraceId())}),p(1),d()}if(a&2){let t=k();m(),A(" ",t.copyLabel()," ")}}var O=class a{data=r(R);snackBarRef=r(h);clipboard=r(gt);copyLabel=X("Copy trace id");copyTraceId(){this.data.traceId!==null&&(this.clipboard.copy(this.data.traceId),this.copyLabel.set("Copied"))}close(){this.snackBarRef.dismiss()}static \u0275fac=function(t){return new(t||a)};static \u0275cmp=x({type:a,selectors:[["sny-error-snackbar"]],decls:12,vars:3,consts:[[1,"error-snackbar"],["aria-hidden","true"],[1,"text"],[1,"code"],["mat-button","","type","button"],["mat-icon-button","","type","button","aria-label","Close",3,"click"],["mat-button","","type","button",3,"click"]],template:function(t,e){t&1&&(l(0,"div",0)(1,"mat-icon",1),p(2,"error"),d(),l(3,"div",2)(4,"span"),p(5),d(),l(6,"span",3),p(7),d()(),E(8,Ft,2,1,"button",4),l(9,"button",5),f("click",function(){return e.close()}),l(10,"mat-icon",1),p(11,"close"),d()()()),t&2&&(m(5),L(e.data.message),m(2),L(e.data.code),m(),D(e.data.traceId?8:-1))},dependencies:[V,I,ft,st,rt],styles:[".error-snackbar[_ngcontent-%COMP%]{display:flex;align-items:center;gap:var(--sny-space-3);color:var(--sny-on-error-container)}.text[_ngcontent-%COMP%]{display:flex;flex-direction:column;flex:1}.code[_ngcontent-%COMP%]{font:var(--sny-type-caption);font-family:var(--sny-font-mono)}button[_ngcontent-%COMP%]{color:var(--sny-on-error-container)}"],changeDetection:0})};var Nt=429,xt=class a{snackBar=r(vt);success(o){this.snackBar.open(o,void 0,{duration:ct.successSnackbarMillis,politeness:"polite"})}error(o){let t={message:Lt(o),code:o.code,traceId:o.traceId};this.snackBar.openFromComponent(O,{data:t,politeness:"assertive",panelClass:"sny-snackbar-error"})}static \u0275fac=function(t){return new(t||a)};static \u0275prov=b({token:a,factory:a.\u0275fac,providedIn:"root"})};function Lt(a){if(a.httpStatus===Nt){let o=a.retryAfterSeconds;return o!==null?`Too many requests. Try again in ${o} seconds.`:"Too many requests. Try again in a moment."}return a.message}export{gt as a,xt as b,Lt as c};

#!/bin/bash
set -u
export PATH=/usr/local/bin:/usr/bin:/bin:/sbin:/usr/sbin
umask 022
app=/opt/games/usr/appstore/webapps/clyde.models
work=/run/clyde-models
god=/usr/tesla/UI/assets/ap_visualization.zip
godlog=/var/log/apviz/current
ue=/opt/unreal-apviz/UnrealApViz/Content
pak=$ue/TeslaPaks/PoppyseedEgo.pak
dir=$ue/Paks
chunk=pakchunk0-Linux.pak
patch=pakchunk99-Linux_P.pak
log=/var/log/unreal-apviz/current
flag=FEATURE_enableUnrealApViz
mkdir -p "$work" || exit 1
cd "$work" || exit 1
dv(){ timeout 3 lv "$1" 2>/dev/null | tr -d '"\r\n'; }
park_state(){
 local gear
 gear=$(dv VAPI_shiftState)
 case "$gear" in
 P) echo explicit;;
 '<invalid>')
   if [ "$(dv VAPI_parkBrakeApplied)" = true ] &&
      [ "$(dv VAPI_driveRailOn)" = false ] &&
      [ "$(dv VAPI_parkBrakeSpinner)" = false ] &&
      [ "$(dv DAS_dualParkBrakeFailureRequiresDriverAssistance)" = false ] &&
      [ "$(dv VAPI_vehicleSpeed)" = '<invalid>' ] &&
      [ "$(timeout 3 /usr/local/bin/car-is-parked)" = parked ] &&
      [ "$(dv VAPI_shiftState)" = '<invalid>' ]; then echo parked; else echo unknown; fi;;
 *) echo unknown;;
 esac
}
park(){ [ "$(park_state)" = explicit ]; }
can_restore(){ case "$(park_state)" in explicit|parked) return 0;; *) return 1;; esac; }
gemini(){ grep 'set_wheel_type_by_gtw_name:' "$godlog" 2>/dev/null | tail -1 | grep -q GEMINI_19_SQUARE; }
is_y(){ case "$1" in su27|bastion|gt|touring|trail) return 0;; *) return 1;; esac; }
run(){ sv status "/service/$1" 2>/dev/null | grep -q '^run:'; }
engine(){
 if run unreal-apviz; then run apviz && echo unknown || echo Unreal
 elif run apviz; then echo Godot
 else echo unknown; fi
}
correct(){ case "$1:$(dv "$flag")" in Godot:false|Unreal:true) return 0;; *) return 1;; esac; }
stock(){ [ "$(cat /etc/customer-version)" = 2026.26.200.11 ] && [ "$(dv VAPI_carType)" = ModelY ]; }
hash(){ local line; line=$(sha256sum "$1") && [ "${line%% *}" = "$2" ]; }
mounted(){ awk -v f="$1" '$5==f{found=1}END{exit !found}' /proc/self/mountinfo; }
own(){ [ "$1" -ef "$2" ]; }
detect(){
 local n=0
 for point in "$god" "$pak" "$dir"; do
  if mounted "$point"; then
   case "$point" in
    "$god") own "$god" "$work/selected.zip" || { echo foreign;return; };;
    "$pak") own "$pak" "$work/roadster.pak" || { echo foreign;return; };;
    "$dir") own "$dir" "$work/paks" || { echo foreign;return; };;
   esac
   n=$((n+1))
  fi
 done
 if [ "$n" = 0 ]; then echo factory
 elif [ -s model ]; then cat model
 else echo partial; fi
}
ready(){
 local target=$1 i stable=0
 for ((i=0;i<20;i++)); do
  sleep 1
  if [ "$(engine)" = "$target" ] && correct "$target" && [ "$(dv GUI_apVizAlive)" = true ]; then
    stable=$((stable+1)); [ "$stable" -ge 4 ] && return 0
  else stable=0; fi
 done
 return 1
}
service(){ case "$1" in Godot) echo /service/apviz;; Unreal) echo /service/unreal-apviz;; *) return 1;; esac; }
reload(){ local svc; svc=$(service "$1") && timeout 12 sv restart "$svc" && ready "$1"; }
unhook(){
 local pair point src
 for pair in "$dir:paks" "$pak:roadster.pak" "$god:selected.zip"; do
  point=${pair%:*};src=${pair#*:}
  if mounted "$point"; then
   own "$point" "$work/$src" || return 1
   if ! umount "$point"; then
     [ "$point" = "$god" ] && mounted "$point" && own "$point" "$work/$src" || return 1
     umount -l "$point" || return 1
   fi
   if mounted "$point"; then return 1; fi
  fi
 done
 rm -f model selected.zip roadster.pak "paks/$patch" "paks/$chunk"
}
restore(){
 local e=$1
 unhook && reload "$e" || return 1
 if [ "$e" = Godot ]; then
   hash "$god" c87b77f94d0cb5871e52e81ac01ff29b68f5fd1f41a77a7e33fe004ced9eabf0 || return 1
 fi
}
say(){ printf '%s\n' "$1" >msg.new && mv -f msg.new msg; echo "$1" >&2; }
fail(){ say "$1"; exit 1; }
engine_change(){
 local target=$1 svc val=false
 svc=$(service "$target") || return 1
 [ "$target" = Unreal ] && val=true
 timeout 12 sdv "$flag" "$val" || return 1
 sleep 2
 correct "$target" || return 1
 if ! run "${svc##*/}"; then timeout 12 sv up "$svc" || return 1; fi
 ready "$target"
}
bind(){ mount --bind "$1" "$2" && own "$1" "$2"; }
prepare(){
 local free
 free=$(df -kP "$work" | awk 'END{print $4}')
 [[ "$free" =~ ^[0-9]+$ ]] && [ "$free" -gt 350000 ] || return 1
 case "$1" in
  roadster)
   [ "$old" = Unreal ] || return 1
   grep 'Spawned Ego Model' "$log" | tail -1 | grep -qi 'Bayberry' || return 1
   [ "$(ls -A "$dir")" = "$chunk" ] || return 1
   hash "$pak" 60b7c7ef16dd2f4affd0854e73d5de793e7e3de62bf44fc00f843174b1a6fe0e || return 1
   hash "$dir/$chunk" 74df8f498a89a93734706c188be52285d3b7ec36a85d2232aa3389fe807cc5ea || return 1
   mkdir -p paks && cp "$dir/$chunk" "paks/$chunk" && cp "$app/assets/$patch" "paks/$patch" && cp "$app/assets/RoadsterEgo.pak" roadster.pak || return 1
   hash "paks/$patch" c99920f69161d9ed36ab81b7e1140da0b173aa689c6370b4342366ea4a31c111 && hash roadster.pak 719e0b6df255de675a522c76215f92534cf438e379a38277319950995e85f2f0 && chmod 644 roadster.pak paks/*.pak;;
  *)
   [ "$old" = Godot ] || return 1
   local sum profile=arc
   case "$1" in
    su27) sum=04a16bf8e5af2a3d0bea7b99b324afa2cefe6f6b29efda2a2920062fadce62fc;;
    bastion) sum=7532295774e97f7dd2f2c2e5ed29d24fac53b794860260aa2b74ddfca091b0b4;;
    gt) sum=bfe6c255c68e62648b146a330fb7d672d24602fb9681781dcbd5712590db65de;;
    touring) sum=82f52306fb9998024b8bced6f671526cf5e296ec566778e885be114ea0b635c3;;
    trail) sum=42e39ad3ed7c33ab3086f5d79d83b6c0aca0ea7060b923247fb41b86e4282038;;
    arcyv12) sum=d00aa713d50ab099cff7868289ee2f88e2511f87a7841f9841c2c0158bcfcefd;;
    arcys1) sum=3ae9385577ae6332d1eb7391ec731abaa87431f558bc532b9a6ce4226e9bc8cf;;
    arcyrs4) sum=7e5efabad79fd819831648e43e1efb4d39f488d245e04395ab54a62b2f6791c9;;
    arcygt8) sum=baf0286f4b3e6609481b12aa80d8aeab7355166f99dbcbc24c6ecacfa357f674;;
    arcyn7) sum=7841cf6dbbea2a5b94d61bbf546e65d9cd99e6f988a3e584707b0ebd98f15dbc;;
    arcyr9) sum=d29a1411859377458d6a21cca828f6dba09f70bf6778d0145862c5f492287fb3;;
    arcyc8) sum=56ebbe3ba0995cb9c4a808453365e0c2cbf11fb33b1602edfe927627a0a200ee;;
    arcyfx2) sum=f25a03aa6dfccb4641dd88b131b5d319a2f8838c972f18b1014b9d02af57b11b;;
    arcynx9) sum=b6387e593e1b97fda95701de512d3d2efc9f2ed4f5d493659cddf684fd548204;;
    arcydx6) sum=de44004b2a60b7fec21c073d245f1152a882771bf941d1ab312fda5321b4a4b6;;
    *) return 1;;
   esac
   hash "$god" c87b77f94d0cb5871e52e81ac01ff29b68f5fd1f41a77a7e33fe004ced9eabf0 && hash "$app/assets/$1.zip" "$sum" || return 1
   cp "$app/bin/model-merge" merge && chmod 700 merge || return 1
   rm -f selected.zip
   if is_y "$1"; then profile="$1"; fi
   ./merge "$god" "$app/assets/$1.zip" selected.zip "$profile" && chmod 644 selected.zip;;
 esac
}
verify_body(){
 if [ "$old" = Unreal ]; then
   tail -c "+$((offset+1))" "$log" | grep 'Spawned Ego Model' | tail -1 | grep -qi Poppyseed
   return $?
 fi
 is_y "$cmd" || return 0
 local i next mark
 mark="ClydeY ready $cmd finish=bounded-v1"
 for ((i=0;i<8;i++)); do
    next=$(stat -c %i "$godlog" 2>/dev/null) || next=missing
    if [ "$next" != missing ]; then
       if [ "$next" != "$logid" ] || [ "$(wc -c <"$godlog")" -lt "$offset" ]; then offset=0; fi
       if tail -c "+$((offset+1))" "$godlog" | grep -Fq "$mark"; then
         echo "confirmed $mark" >&2
         return 0
       fi
    fi
    sleep 1
 done
 echo "no fresh $mark in apviz output" >&2
 return 1
}
job(){
 local cmd=$1 old current target
 old=$(engine); current=$(detect)
 [ "$current" != foreign ] || fail FOREIGN
 if [ "$cmd" = restore ]; then
   [ "$current" != factory ] || fail FACTORY
   if [ "$old" = unknown ]; then old=$(cat prior 2>/dev/null); fi
   can_restore && can_restore || fail PARK
   restore "$old" && say RESTORED || fail CHECK
   return
 fi
 park || fail PARK
 [ "$current" = factory ] || fail RESTORE_FIRST
 if [ "$cmd" = rescue ]; then
    stock && [ -s prior ] || fail CHECK
    engine_change "$(cat prior)" && say ROLLBACK || fail CHECK
    return
 fi
 stock && correct "$old" && [ "$(dv GUI_apVizAlive)" = true ] || fail INCOMPATIBLE
 printf '%s' "$old" >prior || fail CHECK
 case "$cmd" in
  Unreal|Godot)
    [ "$old" != "$cmd" ] || fail SAME
    [ -x /opt/unreal-apviz/UnrealApViz/Binaries/Linux/UnrealApViz ] && [ -x /usr/bin/godot ] || fail INCOMPATIBLE
    park || fail PARK
    say SWITCHING
    if engine_change "$cmd"; then say ENGINE_OK
    else engine_change "$old" && say ROLLBACK || fail CHECK; fi;;
  *)
    if [ "$old" = Godot ] && ! is_y "$cmd" && gemini; then fail WHEELS; fi
    local offset=0 logid="" fallback=ROLLBACK
    echo "prepare profile=$cmd engine=$old" >&2
    say BUILDING
    prepare "$cmd" || fail RESOURCE
    [ "$(detect)" = factory ] && [ "$(engine)" = "$old" ] && park || fail PARK
    say APPLYING
    if [ "$old" = Unreal ]; then
     offset=$(wc -c <"$log") || fail RESOURCE
     printf '%s' "$cmd" >model || fail CHECK
     bind "$work/roadster.pak" "$pak" && bind "$work/paks" "$dir"
    else
     if is_y "$cmd"; then
       logid=$(stat -c %i "$godlog" 2>/dev/null) && offset=$(wc -c <"$godlog") || { rm -f selected.zip; fail NO_LOG; }
     fi
     printf '%s' "$cmd" >model || fail CHECK
     bind "$work/selected.zip" "$god"
    fi
    if [ $? -eq 0 ] && reload "$old"; then
      if verify_body && correct "$old" && [ "$(dv GUI_apVizAlive)" = true ]; then say APPLIED; return; fi
      if is_y "$cmd"; then fallback=NOT_LOADED; fi
    fi
    restore "$old" && say "$fallback" || fail CHECK;;
 esac
}
if [ "${1:-}" = worker ] && [ "$#" = 2 ] && [ /proc/self/fd/9 -ef "$work/lock" ]; then
 flock -n 9 || exit 1
 job "$2"
 exit $?
fi
exec 9>lock
cmd=${1:-status}
case "$cmd" in
 status)
   busy=false; if flock -n 9; then flock -u 9; else busy=true; fi
   ps=$(park_state);p=false;[ "$ps" = explicit ] && p=true
   blocked=false;gemini && blocked=true
   cfg=$(dv "$flag"); case "$cfg" in true|false) ;; *) cfg=null;; esac
   compatible=false;stock && compatible=true
   printf '{"parking":"%s","blocked":%s,"engine":"%s","flag":%s,"model":"%s","park":%s,"busy":%s,"compatible":%s,"msg":"%s"}\n' "$ps" "$blocked" "$(engine)" "$cfg" "$(detect)" "$p" "$busy" "$compatible" "$(cat msg 2>/dev/null)";;
 rescue|restore|Godot|Unreal|su27|bastion|gt|touring|trail|roadster|arcyv12|arcys1|arcyrs4|arcygt8|arcyn7|arcyr9|arcyc8|arcyfx2|arcynx9|arcydx6)
   flock -n 9 || { echo '{"error":"BUSY"}';exit 0; }
   say WAIT
   setsid /bin/bash "$app/backend/helper.sh" worker "$cmd" </dev/null >job.log 2>&1 6>&- 7>&- 8>&- 9>&9 &
   echo '{"queued":true}';;
 worker) exit 64;;
 *) exit 64;;
esac

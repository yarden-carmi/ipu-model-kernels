{% set in1_d3 = in0_d2 %}
{% set O = out0_d2 %}
{% set ic = (in0_d1 + 127)//128 %}
{% set oc = (out0_d1 + 127)//128 %}
{% set pc = ic %}
{% set ds = cr.ds128 ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qw = cr.qf_weights ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set s = stride %}
{% set p = padding %}
{% set w = in1_d3 %}
{% set lp = lpix %}
{% set rp = rpix %}
{% set lr = lrows %}
{% set rr = rrows %}
{% set zL = [p, lr]|min %}
{% set cL = [[lr - zL, w]|min, 0]|max %}
{% set zLa = lr - zL - cL %}
{% set xr0 = s*rfirst - p %}
{% set cR = [[rr, w - xr0]|min, 0]|max %}
{% set zRa = rr - cR %}
{% set paired = stride == 1 and kw == 3 and p == 1 and ic == 1 and O % 2 == 0 and oc >= 2 %}
{% set tmp = cr.epilogue %}
{% set direct = [cin//3,30]|min %}
{% macro pad_store(src) %}
 MULT.VE LR0 {{ src }} 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.pad }} LR9 ; INC LR9 1
{%- endmacro %}
{% macro step(r,n) %}
{% for k in range(0,n,255) %}
 INC {{ r }} {{ [255,n-k]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro sum_pair() %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; SET LR7 CR0 ;;
 MULT.RC.VE LR1 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ tmp }} LR7 ;;
{% endmacro %}
{% macro component(k,base,start=0,end=-1) %}
 {% set end = cin if end == -1 else end %}
 SET LR14 LR5 ; LD.MULT.CYCLIC LR13 {{ base }} LR0 ;;
 {% if start %} INC LR14 {{ start }} ;; {% endif %}
 {% if end-start > 1 %}
part_{{ k }}:
 MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{ base }} LR0 ; INC LR13 1 ; INC LR14 1 ; BLT.S LR14 {{ 'LR11' if end == cin else 'LR12' }} part_{{ k }} ;;
 {% endif %}
 MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR13 1 ; INC LR14 1 ;;
{% endmacro %}
{% macro save_part() %}
 SET LR7 CR0 ;;
 INC LR7 4 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ tmp }} LR7 ;;
 LD.MULT R0 LR7 {{ tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.SUB ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ tmp }} LR7 ;;
{% endmacro %}
{% macro restore_part() %}
 DEC LR7 1 ; LD.MULT R0 LR7 {{ tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT R0 LR7 {{ tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ;;
{% endmacro %}
{% macro adjust(tag,dst,tap) %}
 SET LR13 LR3 ; SET LR15 LR3 ; SET LR7 CR0 ;;
 INC LR13 {{ [254,tap*cin]|min }} ; INC LR15 {{ 2+cin }} ; INC LR7 {{ dst }} ;;
 INC LR13 {{ 2+tap*cin-([254,tap*cin]|min) }} ;;
 SET LR14 CR0 ;;
adjust_{{ tag }}:
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR15 {{ cr.weights }} LR0 {% if direct %}; BLT.S LR14 LR12 adjust_{{ tag }}_direct {% endif %};;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qw }} {{ tmp }} LR7 ; INC LR13 1 ; INC LR15 1 ;;
 INC LR7 1 ; INC LR14 1 ; BLT.S LR14 LR10 adjust_{{ tag }} ;;
 {% if direct %}
 BLT.S CR0 CR1 adjust_{{ tag }}_done ;;
adjust_{{ tag }}_direct:
 ACTIVATE.QUANTIZE identity {{ ds }} {{ qw }} {{ tmp }} LR7 ; INC LR13 1 ; INC LR15 1 ;;
 INC LR7 1 ; INC LR14 1 ; BLT.S CR0 CR1 adjust_{{ tag }} ;;
adjust_{{ tag }}_done:
 {% endif %}
{% endmacro %}
{% macro zeros(label,count) %}
{% if count %}
 SET LR14 CR0 ; SET LR15 CR0 ;;
 {{ step('LR15',count-1) }}
{{ label }}:
 {{ pad_store('CR0') }} ; INC LR14 1 ; BLT.S LR14 LR15 {{ label }} ;;
{% endif %}
{% endmacro %}
{% macro copy(label,count,src) %}
{% if count %}
 SET LR10 CR0 ;;
 {{ step('LR10', src) }}
 SET LR6 CR0 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
{% if count > 1 %}
 SET LR11 CR0 ;;
 {{ step('LR11', count-2) }}
{{ label }}:
 {{ pad_store('CR1') }} ; LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR6 1 ; INC LR10 1 ; BLT.S LR6 LR11 {{ label }} ;;
{% endif %}
 {{ pad_store('CR1') }} ; INC LR10 1 ;;
{% endif %}
{% endmacro %}
{% macro dense_tap(tag,src,x,c,start,lanes,single,reuse=false) %}
  {% if not single %}
  SET LR14 CR0 ; SET LR15 CR0 ;;
  {% if not reuse %}LD.MULT R0 LR4 {{ src }} ; INC LR4 1 ;;{% endif %}
  {% if start %} INC LR14 {{ start }} ;; {% endif %}
  DEC LR14 1 ; INC LR15 {{ start+lanes }} ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
  LD.MULT.CYCLIC LR13 {{ cr.weights }} LR1 ; INC LR13 1 ;;
  {% if lanes > 1 %}
  DEC LR15 2 ;;
{{ tag }}_s{{ x }}_{{ c }}_dual:
  MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR14 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
  MULT.RC.VE LR1 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR1 ; INC LR13 1 ; BLT.S LR14 LR15 {{ tag }}_s{{ x }}_{{ c }}_dual ;;
  {% endif %}
  MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR14 1 ; INC LR13 1 ;;
  MULT.RC.VE LR1 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ;;
  {% else %}
  SET LR14 CR0 ; SET LR15 CR0 ;;
  {% if not reuse %}LD.MULT R0 LR4 {{ src }} ; INC LR4 1 ;;{% endif %}
  {% if start %} INC LR14 {{ start }} ;; {% endif %}
  DEC LR14 1 ; INC LR15 {{ start+lanes }} ;;
  DEC LR13 1 ;;
  DEC LR15 3 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
  {% if lanes > 1 %}
{{ tag }}_s{{ x }}_{{ c }}_single:
  MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ; INC LR14 1 ; BLT.S LR14 LR15 {{ tag }}_s{{ x }}_{{ c }}_single ;;
  {% endif %}
  MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR13 1 ; INC LR14 1 ;;
  {% endif %}
{% endmacro %}
{% macro region(tag,src,count,start) %}
{% if count > 0 %}
 SET LR5 CR0 ; SET LR6 CR0 ;;
{% if start < 0 %}
 DEC LR5 {{ -start }} ;;
{% else %}
 {{ step('LR5', start) }}
{% endif %}
 SET LR10 CR0 ;;
 {{ step('LR10', count-1) }}
{{ tag }}_px:
 SET LR4 LR5 ; SET LR13 LR3 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR1 ; INC LR13 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD.FIRST ; INC LR13 1 ;;
 MULT.RC.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; SET LR9 CR0 ; SET LR12 CR0 ;;
 INC LR12 1 ;;
{{ tag }}_ky:
{% for x in range(kw) %}
 {% for c in range(ic) %}
 {% set n = [128,in0_d1-128*c]|min %}
 {% set sp = n %}
 {% if sp == n %}
{{ dense_tap(tag,src,x,c,0,n,true) }}
 {% elif x == 0 or w >= 512 %}
{{ dense_tap(tag,src,x,c,0,sp,true) }}
{{ dense_tap(tag,src,x,c,sp,n-sp,false,true) }}
 {% else %}
{{ dense_tap(tag,src,x,c,0,n-sp,false) }}
{{ dense_tap(tag,src,x,c,n-sp,sp,true,true) }}
 {% endif %}
 {% endfor %}
{% endfor %}
 INC LR9 1 ;;
 BLT.S LR9 LR12 {{ tag }}_ky ;;
 MULT.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.MAX ;;
 ACTIVATE.QUANTIZE generic {{ ds }} {{ qo }} {{ cr.out0 }} LR8 ; INC LR8 {{ oc }} ; INC LR5 {{ pc*stride }} ; INC LR6 1 ; BLT.S LR6 LR10 {{ tag }}_px ;;
{% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
 INC LR1 128 ; DEC LR13 1 ;;
{% macro lut_row(i) %}
 LD.LUT {{ i }} {{ cr.lut }} LR13 ; INC LR13 1 ;;
{% endmacro %}
{% for i in range(5) %}{{ lut_row(i) }}{% endfor %}
 SET LR15 CR0 ;;
 LD.MULT R1 LR15 {{ cr.weights }} ;;
{% if not paired %}
 SET LR2 CR0 ; SET LR3 CR0 ;;
 INC LR3 1 ;;
 SET LR9 CR0 ;;
 DEC LR9 1 ;;
{{ zeros('zl', zL*ic) }}
{{ copy('cl', cL*ic, 0) }}
{{ zeros('zla', zLa*ic) }}
{{ copy('cr', cR*ic, xr0*ic) }}
{{ zeros('zr', zRa*ic) }}
output_chunk:
 SET LR8 LR2 ;;
 DEC LR8 {{ oc }} ;;
{{ region('rl', cr.pad, lp, -1) }}
{{ region('ri', cr.in0, O - lp - rp, (s*lp - p)*ic - 1) }}
{{ region('rr', cr.pad, rp, lr*ic - 1) }}
 INC LR2 1 ; ADD LR3 LR3 {{ cr.weight_block }} ;;
 SET LR15 CR0 ;;
 INC LR15 {{ oc }} ;;
 BLT.S LR2 LR15 output_chunk ;;
{% else %}
 SET LR9 CR0 ; SET LR3 CR1 ; SET LR2 CR0 ;;
 INC LR9 8 ; MULT.VE LR1 CR0 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ tmp }} LR9 ;;
 SET LR10 CR0 ; SET LR5 CR0 ;;
 INC LR10 {{ cin-1 }} ; DEC LR5 1 ;;
 SET LR11 LR10 ;;
 DEC LR11 2 ;;
paired_chunk:
 SET LR12 CR0 ;;
 INC LR12 {{ direct }} ;;
 {{ adjust('c',10,2) }}
 {{ adjust('a',10+cin,0) }}
 SET LR4 LR5 ; SET LR6 LR2 ;;
 {% if direct > 1 %} DEC LR12 3 ;; {% endif %}
pair_loop:
 SET LR15 LR4 ; SET LR13 LR3 ;;
 INC LR15 1 ; LD.MULT.CYCLIC LR15 {{ cr.in0 }} LR0 ;;
 INC LR15 1 ; LD.MULT.CYCLIC LR15 {{ cr.in0 }} LR1 ;;
 {{ sum_pair() }}
 LD.MULT R0 LR7 {{ tmp }} ;;
 SET LR15 LR3 ; LD.MULT.CYCLIC LR15 {{ cr.weights }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD.FIRST ; INC LR15 1 ; LD.MULT.CYCLIC LR15 {{ cr.weights }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR13 {{ cin+2+direct }} ;;
 {{ component(0,cr.weights,direct) }}
 {{ save_part() }}
 {{ restore_part() }}
 INC LR4 2 ; LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR13 CR0 ;;
 INC LR13 10 ;;
 {{ component(1,tmp) }}
 {% if direct %}
 DEC LR4 1 ; SET LR13 LR3 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
 INC LR13 {{ cin+2 }} ;;
 {{ component('even_b',cr.weights,0,direct) }}
 INC LR4 1 ;;
 {% endif %}
 DEC LR4 2 ; SET LR13 LR3 ;;
 INC LR13 2 ; LD.MULT R0 LR9 {{ tmp }} ; BLT.S LR4 CR0 left_ready ;;
 LD.MULT R0 LR4 {{ cr.in0 }} ;;
left_ready:
 {{ component(2,cr.weights) }}
 MULT.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{ ds }} {{ qo }} {{ cr.out0 }} LR6 ;;
 {{ restore_part() }}
 INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR13 CR0 ;;
 INC LR13 {{ 10+cin }} ;;
 {{ component(3,tmp) }}
 {% if direct %}
 INC LR4 1 ; SET LR13 LR3 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
 INC LR13 {{ cin+2 }} ;;
 {{ component('odd_b',cr.weights,0,direct) }}
 DEC LR4 1 ;;
 {% endif %}
 INC LR4 2 ; SET LR13 LR3 ;;
 INC LR13 {{ 2+cin }} ; LD.MULT R0 LR9 {{ tmp }} ;;
 INC LR13 {{ cin }} ; BLT.S {{ cr.window_jump }} LR4 right_ready ;;
 LD.MULT R0 LR4 {{ cr.in0 }} ;;
right_ready:
 {{ component(4,cr.weights) }}
 MULT.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.MAX ; INC LR6 {{ oc }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ qo }} {{ cr.out0 }} LR6 ;;
 DEC LR4 1 ; INC LR6 {{ oc }} ; BLT.S LR4 {{ cr.window_jump }} pair_loop ;;
 INC LR2 1 ; ADD LR3 LR3 {{ cr.weight_block }} ;;
 BLT.S LR2 {{ cr.row_last }} paired_chunk ;;
{% endif %}
 HALT ;;

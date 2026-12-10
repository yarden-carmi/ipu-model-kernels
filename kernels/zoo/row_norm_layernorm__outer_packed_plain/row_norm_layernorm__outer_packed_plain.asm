{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set slots = ['LR0','LR3'] %}
{% set k = channels %}
{% set step = cr.K %}
{% macro scalar(op='ADD',imm='CR1',fmt=q) %}
 MULT.VE LR0 {{ imm }} 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}
{% endmacro %}
{% macro mac(slot,op='ADD',src='R0') %}
 MULT.RC.VV {{ slot }} {{ src }} 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }}
{% endmacro %}
{% macro encode(reg,pieces,ds=full) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 {% for i in range(pieces-1) %}
 LD.MULT R0 {{ reg }} {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC {{ reg }} 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
    {% endfor %}
{% endmacro %}
{% macro average(staged=false) %}
 {% if not staged %}{{ encode('LR0',1) }}{% endif %}
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR0 ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
 {% for i in range(2) %}
  {% for slot in slots %}
  {% if not (i == 1 and loop.last) %}
   MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}
 {% if i == 0 and loop.first %} ; LD.MULT.CYCLIC LR1 {{ cr.crow }} LR3{% endif %}
  {% if loop.last and i == 0 %} ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
  {% endif %}
 {% endfor %}
 {% endfor %}
{% endmacro %}
{% macro sum_chunk(ds,first=false,advance=false) %}
 MULT.EE LR12 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD{% if first %}.FIRST{% endif %} ; ADD LR5 LR5 LR13 ; LD.MULT R0 LR5 {{ cr.in0 }}
{% endmacro %}
{% macro center(ds,advance) %}
 LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR1 CR0 ; INC LR9 1 ;;
 INC LR1 27 ;;
 MULT.EE LR12 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.tmp }} ; ADD LR5 LR5 LR13 ;;
 MULT.EE LR11 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.SUB ;;
 {% for i in range(2) %}
 {{ scalar('SUB') }}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% else %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ; BLE.S LR5 LR6 center_loop ;;
{% endmacro %}
{% macro center_cached(ds,advance,src) %}
 MULT.RC.VE {{ src }} CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST{% if src == 'LR15' %} ; INC LR9 1{% else %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3{% endif %} ;;
 {% for slot in slots %}
  MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
{% endmacro %}
{% macro variance(first=false,next=false) %}
 {% if k > 2 %}
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if first %}.FIRST{% endif %} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {% for i in range(2) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.first %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3{% endif %} ;;
 {% endfor %}
 MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR9 1
 {% else %}
 {# Use the leading centered piece for the variance, retaining both pieces for affine. #}
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ full }}{% if next %} ; INC LR9 2 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %}
 {% endif %}
{% endmacro %}
{# Multiply two-piece factors using the fourth cyclic slot for the transient. #}
{% macro affine(ds,advance,prefetch=false,ready=false) %}
 {% if not prefetch %}SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;{% elif not ready %}SET LR10 LR11 ;;{% endif %}
 {# Multiply the hardware rsqrt by both weight pieces. #}
 {% for i in range(2) %}
   {{ mac('LR0','ADD.FIRST' if loop.first else 'ADD') }} ;;
    {{ mac('LR4') }}{% if not loop.last %} ; ADD LR10 LR10 {{ step }} ; LD.MULT R0 LR10 {{ cr.gamma }}{% else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
   {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
   DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR6 ;;
   {{ mac('LR6','ADD.FIRST') }} ; INC LR9 1 ; LD.MULT R1 LR9 {{ cr.tmp }} ;;
   {{ mac('LR6',src='R1') }} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR6 ;;
  {{ mac('LR6') }} ; SET LR10 LR11 ; INC LR9 1 ; LD.MULT R0 LR10 {{ cr.beta }} ;;
 {% for i in range(2) %}
     {{ scalar() }}{% if not loop.last %} ; ADD LR10 LR10 {{ step }} ; LD.MULT R0 LR10 {{ cr.beta }}{% endif %} ;;
    {% endfor %}
{% endmacro %}

 {% for i in range(5) %}
 {% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
 {% endfor %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 INC LR3 128 ;;
 SET LR4 LR3 ;;
 INC LR4 128 ;;
 SET LR15 CR0 ;;
 row_loop:
 {% if in0_d1 > 64 and in0_d1 % 64 %}
 SET LR7 LR13 ;;
 DEC LR7 1 ;;
 BNE LR2 LR7 full_input_group ;;
 SET LR7 CR0 ;;
 INC LR7 {{ in0_d1 % 64 }} ; B input_group_ready ;;
 full_input_group:
 SET LR7 CR0 ;;
 INC LR7 64 ;;
 input_group_ready:
 {% endif %}
 SET LR12 CR0 ;;
 lane_loop:
 SET LR5 LR2 ; SET LR9 CR0 ; ADD LR6 LR2 {{ cr.M }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 ADD LR11 LR12 LR3 ; LD.MULT R1 LR5 {{ cr.in0 }} ;;
 SUB LR6 LR6 LR13 ; {{ scalar('ADD.FIRST','CR0') }} ;;
 {% if k > 1 %}
 sum_loop:
 {{ sum_chunk(full) }} ;;
 MULT.EE LR11 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.SUB ; BLT.S LR5 LR6 sum_loop ;;
 {% endif %}
 MULT.EE LR12 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0 ;;
 MULT.EE LR11 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.SUB ;;
 {{ average() }}
 SET LR1 CR0 ; SET LR5 LR2 ; INC LR9 31 ;;
 INC LR1 27 ;;
 {{ encode('LR1',2) }}
 center_loop:
 {{ center(full,true) }}
 SET LR9 CR0 ; SET LR5 LR2 ; {{ scalar('ADD.FIRST','CR0') }} ;;
 INC LR9 32 ;;
 variance_loop:
 {{ variance() }} ; ADD LR5 LR5 LR13 ;;
 BLE.S LR5 LR6 variance_loop ;;
 LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0 ;;
 {{ average() }}
 LD.MULT R0 LR0 {{ cr.epsilon }} ; SET LR1 CR0 ;;
  {{ scalar() }} ; INC LR1 8 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
   INC LR1 3 ;;
  {# Keep v and seed² as two-piece factors for one Newton correction. #}
  {{ encode('LR1',2) }}
  DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
  INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ;;
  MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ;;
  {{ encode('LR1',2) }}
  SET LR10 CR1 ; LD.MULT R0 LR10 {{ cr.epsilon }} ;;
  {{ scalar('ADD.FIRST') }} ; DEC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {{ mac('LR3','SUB') }} ;;
  {{ mac('LR4','SUB') }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {{ mac('LR3','SUB') }} ;;
  {{ mac('LR4','SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {{ mac('LR0','ADD.FIRST') }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.epsilon }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ;;
  {{ mac('LR4','ADD.FIRST') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
   LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ;;
   SET LR11 CR0 ; SET LR9 CR0 ; SET LR14 LR8 ;;
   INC LR9 32 ; SET LR1 CR0 ;;
   INC LR1 9 ; ADD LR6 LR4 LR3 ;;
 affine_loop:
 {{ affine(full,true) }}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR14 ; INC LR11 1 ; DEC LR1 1 ;;
 INC LR14 1 ; BLT.S LR11 {{ cr.K }} affine_loop ;;
 SET LR10 LR8 ; SET LR9 CR0 ; SET LR5 CR0 ;;
 {% if channels % 128 == 0 %}
 SET LR6 CR0 ;;
 INC LR6 125 ;;
 fast_pack_chunk:
 SET LR11 CR0 ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR11 {{ full }} ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
 fast_pack_channel:
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR11 {{ full }} ; INC LR11 1 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ; BLT.S LR11 LR6 fast_pack_channel ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR11 {{ full }} ; INC LR11 1 ; INC LR10 1 ; INC LR9 128 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ;;
 INC LR15 1 ; BLT.S LR9 {{ cr.K }} fast_pack_chunk ;;
 B pack_done ;;
 {% else %}
  pack_chunk:
 SET LR11 CR0 ; ADD LR5 LR5 LR3 ;;
 pack_channel:
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR11 {{ full }} ; INC LR10 1 ; INC LR9 1 ;;
 INC LR11 1 ; BEQ LR9 {{ cr.K }} pack_tail ;;
 BLT.S LR9 LR5 pack_channel ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ;;
 INC LR15 1 ; B pack_chunk ;;
 pack_tail:
 SET LR10 CR0 ;;
 INC LR10 3 ; LD.MULT R0 LR10 {{ cr.epsilon }} ;;
 {{ scalar() }} ;;
 {{ scalar('SUB') }} ;;
  ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ;;
  INC LR15 1 ;;
 {% endif %}
 pack_done:
 INC LR12 1 ;;
 BLT.S LR12 LR7 lane_loop ;;
 INC LR2 1 ;;
 BLT.S LR2 LR13 row_loop ;;
  HALT ;;

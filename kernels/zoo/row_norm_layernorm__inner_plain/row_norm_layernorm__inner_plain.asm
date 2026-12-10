{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set slots = ['LR0','LR3'] %}
{% set k = (channels + 127) // 128 %}
{% set step = 'LR13' %}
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
  MULT.RC.VE {{ slot }} LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}
 {% if i == 0 and loop.first %} ; LD.MULT.CYCLIC LR1 {{ cr.crow }} LR3{% endif %}
  {% if loop.last and i == 0 %} ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
  {% endif %}
 {% endfor %}
 {% endfor %}
{% endmacro %}
{% macro sum_chunk(ds,first=false,advance=false) %}
 LD.MULT R0 LR5 {{ cr.in0 }}{% if advance %} ; INC LR5 1{% endif %} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }}
{% endmacro %}
{% macro center(ds,advance) %}
 LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR1 LR8 ;;
 {{ scalar('ADD.FIRST',fmt=iq) }} ; LD.MULT R0 LR1 {{ cr.tmp }}{% if advance %} ; INC LR5 1{% endif %} ;;
 {% for i in range(2) %}
 {{ scalar('SUB') }}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% else %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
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
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ full }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {% for i in range(2) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3{% endif %} ;;
 {% endfor %}
 MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1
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
   {{ mac('LR4') }}{% if not loop.last %} ; ADD LR10 LR10 {{ step }} ; LD.MULT R0 LR10 {{ cr.gamma }}{% else %} ; SET LR1 LR12 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR15 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ mac('LR15','ADD.FIRST') }} ; INC LR9 1 ; LD.MULT R1 LR9 {{ cr.tmp }} ;;
 {{ mac('LR15',src='R1') }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR15 ;;
 {{ mac('LR15') }} ; SET LR10 LR11 ; INC LR9 1 ; LD.MULT R0 LR10 {{ cr.beta }} ;;
 {% for i in range(2) %}
   {{ scalar() }}{% if not loop.last %} ; ADD LR10 LR10 {{ step }} ; LD.MULT R0 LR10 {{ cr.beta }}{% else %} ; SET LR1 LR14 ; INC LR14 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.stage }} LR1{% if advance %} ; INC LR11 1{% if k <= 2 %} ; LD.MULT R0 LR11 {{ cr.gamma }}{% endif %}{% else %} ; ADD LR2 LR2 LR13{% endif %}{% endif %} ;;
  {% endfor %}
  LD.MULT R0 LR1 {{ cr.stage }} ; SET LR10 LR1 ;;
  {{ scalar('SUB',fmt=cr.qf_out0 ~ '.L') }} ; ADD LR10 LR10 {{ cr.M }} ;;
  ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.stage }} LR10 ;;
{% endmacro %}

 {% for i in range(5) %}
 {% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
 {% endfor %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 INC LR3 128 ; SET LR14 CR0 ; SET LR8 CR0 ;;
 SET LR4 LR3 ; INC LR8 27 ; SET LR7 CR0 ;;
 INC LR4 128 ; INC LR7 32 ; SET LR12 CR0 ;;
 ADD LR15 LR4 LR3 ; INC LR12 9 ;;
row_loop:
 {% if k <= 2 %}
 SET LR5 LR2 ; SET LR9 LR7 ; {{ scalar('ADD.FIRST','CR0') }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR4 ;;
 {% for i in range(k) %}
 {% set ds = tail if loop.last else full %}
 MULT.RC.VE {{ 'LR4' if loop.first else 'LR15' }} CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR15{% else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0{% endif %} ;;
 {% endfor %}
 {% else %}
  SET LR5 LR2 ; SET LR9 LR7 ; ADD LR6 LR2 {{ step }} ;;
 {{ scalar('ADD.FIRST','CR0') }} ; DEC LR6 1 ;;
 {{ sum_chunk(full,true) }} ;;
 INC LR5 1 ;;
sum_loop:
 BEQ LR5 LR6 sum_tail ;;
 {{ sum_chunk(full) }} ; INC LR5 1 ; B sum_loop ;;
sum_tail:
 {{ sum_chunk(tail) }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0 ;;
 {% endif %}
 {{ average(true) }}
 SET LR1 LR8 ; SET LR5 LR2 ;;
 {% if k <= 2 %}
 {{ encode('LR1',2) }}
 DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 {% for i in range(k) %}{{ center_cached(tail if loop.last else full,not loop.last,'LR4' if loop.first else 'LR15') }}{% endfor %}
 {% else %}
 {{ encode('LR1',2) }}
center_loop:
 BEQ LR5 LR6 center_tail ;;
 {{ center(full,true) }}
 INC LR9 1 ; B center_loop ;;
center_tail:
 {{ center(tail,false) }}
 {% endif %}
 SET LR9 LR7 ; SET LR5 LR2 ; {{ scalar('ADD.FIRST','CR0') }}{% if k <= 2 %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
 {% if k <= 2 %}
  {% for i in range(k) %}{{ variance(loop.first,not loop.last) }}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0{% endif %} ;;{% endfor %}
 {% else %}
 {{ variance(true) }} ; INC LR5 1 ;;
variance_loop:
 {{ variance() }} ; INC LR5 1 ; BLT.S LR5 LR6 variance_loop ;;
 {% endif %}
  {% if k > 2 %}LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0 ;;{% endif %}
  {{ average(k <= 2) }}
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
  LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ; SET LR11 CR0 ; SET LR9 LR7 ; {% if k <= 2 %}SET LR10 CR0{% else %}SET LR5 LR2{% endif %} ;;
  {% if k <= 2 %}LD.MULT R0 LR0 {{ cr.gamma }} ;;{% endif %}
 {% if k <= 2 %}
 {% for i in range(k) %}{{ affine(tail if loop.last else full,not loop.last,true,loop.first) }}{% endfor %}
 {% else %}
affine_loop:
 BEQ LR5 LR6 affine_tail ;;
 {{ affine(full,true) }} INC LR5 1 ; B affine_loop ;;
affine_tail:
 {{ affine(tail,false) }}
 {% endif %}
 BLT.S LR2 {{ cr.M }} row_loop ;;
 BGE.S LR14 {{ cr.M }} finished ;;
 SUB LR2 LR2 {{ cr.M }} ;;
 ADD LR2 LR2 {{ step }} ; B row_loop ;;
finished:
 SET LR1 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
 SET LR14 CR0 ; SET LR3 LR13 ;;
 {% for bit in range((channels - 1).bit_length() - 1, -1, -1) %}
 {% if not loop.first %}ADD LR14 LR14 LR14 ;;{% endif %}
 {% if ((channels - 1) // 2**bit) % 2 %}INC LR14 1 ;;{% endif %}
 {% endfor %}
transpose_batch:
 SET LR0 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
transpose_channel:
 SET LR5 CR0 ; SET LR15 LR10 ;;
transpose_block:
 SET LR13 CR0 ; SET LR11 CR0 ;;
 INC LR11 127 ;;
 {% if out0_d1 % 128 %}
 SET LR12 CR0 ;;
 INC LR12 {{ out0_d1 // 128 }} ;;
 BNE LR5 LR12 transpose_piece ;;
 DEC LR11 {{ 128 - out0_d1 % 128 }} ;;
 {% endif %}
transpose_piece:
 SET LR2 CR0 ; SET LR7 CR1 ;;
 ADD LR6 LR15 LR4 ; BEQ LR13 CR0 transpose_first ;;
 ADD LR6 LR6 {{ cr.M }} ;;
transpose_first:
 LD.MULT R0 LR6 {{ cr.stage }} ;;
 {% if out0_d1 % 128 == 1 %}BEQ LR11 CR0 transpose_single ;;{% endif %}
 MULT.EE LR0 CR1 0 LR1 {{ full }} {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.transpose_ds }}.L ; ADD LR6 LR6 LR3 ; INC LR7 1 ; LD.MULT R0 LR6 {{ cr.stage }} ;;
 {% if out0_d1 % 128 == 2 %}BLT.S LR11 LR7 transpose_last ;;{% endif %}
transpose_row:
 MULT.EE LR0 CR1 0 LR1 {{ full }} {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.transpose_ds }}.L ; INC LR2 1 ; ADD LR6 LR6 LR3 ; INC LR7 1 ; LD.MULT R0 LR6 {{ cr.stage }} ; BLT.S LR7 LR11 transpose_row ;;
transpose_last:
 MULT.EE LR0 CR1 0 LR1 {{ full }} {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.transpose_ds }}.L ; INC LR2 1 ; ADD LR6 LR6 LR3 ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR13 ;;
 {% if out0_d1 % 128 == 1 %}
 B transpose_piece_end ;;
 transpose_single:
 MULT.EE LR0 CR1 0 LR1 {{ full }} {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.transpose_ds }}.L ; ADD LR6 LR6 LR3 ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR13 ;;
 transpose_piece_end:
 {% endif %}
 INC LR13 1 ; BLT.S LR13 CR1 transpose_piece ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ; SET LR13 CR1 ;;
 MULT.VE LR1 CR1 0 LR1 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR13 {{ cr.tmp }} ;;
 MULT.VE LR1 CR1 0 LR1 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD ;;
 {% if out0_d1 % 128 %}
 SET LR12 CR0 ;;
 INC LR12 127 ;;
 BEQ LR11 LR12 transpose_store_full ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.transpose_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; B transpose_stored ;;
 transpose_store_full:
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
 transpose_stored:
 INC LR8 1 ; INC LR5 1 ;;
 SUB LR15 LR6 LR4 ; SET LR12 CR0 ;;
 SUB LR15 LR15 {{ cr.M }} ;;
 INC LR12 {{ (out0_d1 + 127) // 128 }} ;;
 BLT.S LR5 LR12 transpose_block ;;
 INC LR0 1 ; INC LR9 1 ;;
 SET LR12 CR0 ;; INC LR12 128 ;;
 BLT.S LR0 LR12 transpose_next ;;
 SET LR0 CR0 ; INC LR4 1 ;;
transpose_next:
 BLT.S LR9 LR14 transpose_channel ;;
 BEQ LR9 LR14 transpose_channel ;;
 SET LR10 LR15 ;;
 BLT.S LR10 {{ cr.M }} transpose_batch ;;
 HALT ;;

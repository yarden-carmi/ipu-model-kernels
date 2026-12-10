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
{% macro product(a,na,b,nb,dest) %}
 SET LR1 {{ a }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; SET LR4 {{ b }} ; SET LR8 {{ dest }} ;;
 LD.MULT R0 LR4 {{ cr.tmp }} ;;
 {% for i in range(na) %}{% for j in range(nb) %}
 MULT.RC.VV LR0 R{{ j }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %}{% if nb == 2 and i == 0 and j == 0 %} ; INC LR4 1 ; LD.MULT R1 LR4 {{ cr.tmp }}{% endif %}{% if loop.last and i + 1 < na %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0{% endif %}{% if loop.last and i + 1 == na %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8{% endif %} ;;
 {% endfor %}{% endfor %}
 LD.MULT R0 LR8 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
{% endmacro %}
{% macro newton(n) %}
 {{ product('LR5',n,'LR5',n,'LR7') }}
 {{ product('LR6',3,'LR7',2,'LR9') }}
 {{ product('LR5',n,'LR9',2,'LR10') }}
 SET LR1 LR5 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 {% for i in range(n) %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
 MULT.RC.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if not loop.last %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0{% else %} ; SET LR1 LR10 ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
 LD.MULT R0 LR5 {{ cr.tmp }} ; SET LR1 LR5 ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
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
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 {% for i in range(3) %}
 SET LR1 CR0 ;; {% if i %}INC LR1 {{ i }} ;;{% endif %} LD.MULT.CYCLIC LR1 {{ cr.crow }} LR0 ;;
 SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {% for j in range(3) %}
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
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
 {% for i in range(3) %}
 {{ scalar('SUB') }}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% else %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
{% endmacro %}
{% macro center_cached(ds,advance,src) %}
 MULT.RC.VE {{ src }} CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST{% if src == 'LR15' %} ; INC LR9 1 ; SET LR1 LR8{% else %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3{% endif %} ;;
 {% if src == 'LR15' %}INC LR1 1 ;;{% endif %}
 {% for slot in slots %}
  MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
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
  {% for i in range(3) %}
    {{ mac('LR0','ADD.FIRST' if loop.first else 'ADD') }} ;;
   {{ mac('LR4') }}{% if not loop.last %} ; ADD LR10 LR10 {{ step }} ; LD.MULT R0 LR10 {{ cr.gamma }}{% else %} ; SET LR1 LR12 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR15 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ mac('LR15','ADD.FIRST') }} ; INC LR9 1 ; LD.MULT R1 LR9 {{ cr.tmp }} ;;
 {{ mac('LR15',src='R1') }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR15 ;;
 {{ mac('LR15') }} ; SET LR10 LR11 ; INC LR9 1 ; LD.MULT R0 LR10 {{ cr.beta }} ;;
  {% for i in range(3) %}
     {{ scalar() }}{% if not loop.last %} ; ADD LR10 LR10 {{ step }} ; LD.MULT R0 LR10 {{ cr.beta }}{% endif %} ;;
   {% endfor %}
   ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.stage }} LR14 {% if advance %}; INC LR11 1{% if k <= 2 %} ; LD.MULT R0 LR11 {{ cr.gamma }}{% endif %}{% else %} ; ADD LR2 LR2 LR13{% endif %} ;;
   LD.MULT R0 LR14 {{ cr.stage }} ; SET LR10 LR14 ;;
   {{ scalar('SUB',fmt=cr.qf_out0 ~ '.L') }} ; ADD LR10 LR10 {{ cr.M }} ;;
   ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.stage }} LR10 ;;
   LD.MULT R0 LR10 {{ cr.stage }} ;;
   {{ scalar('SUB',fmt=cr.qf_out0 ~ '.L') }} ; ADD LR10 LR10 {{ cr.M }} ;;
   ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.stage }} LR10 ;;
   INC LR14 1 ;;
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
 {% elif k <= 8 %}
 {# Keep the first two input chunks resident across the mean reduction. #}
 SET LR5 LR2 ; SET LR9 LR7 ; ADD LR6 LR2 {{ step }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR4 ;;
 MULT.RC.VE LR4 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }} ; INC LR5 1 ; DEC LR6 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ;;
 {% for i in range(2,k) %}
 {{ sum_chunk(tail if loop.last else full) }}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0{% else %} ; INC LR5 1{% endif %} ;;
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
  {{ encode('LR1',3) }}
   DEC LR1 1 ;; DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
  {% for i in range(k) %}{{ center_cached(tail if loop.last else full,not loop.last,'LR4' if loop.first else 'LR15') }}{% endfor %}
 {% elif k <= 8 %}
   {{ encode('LR1',3) }}
   DEC LR1 1 ;; DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
  {{ center_cached(full,true,'LR4') }}
  {{ center_cached(full,true,'LR15') }}
  INC LR9 1 ; INC LR5 2 ;;
  {% for i in range(2,k) %}
  {{ center(tail if loop.last else full,not loop.last) }}
  {% if not loop.last %}INC LR9 1 ;;{% endif %}
  {% endfor %}
 {% else %}
 {{ encode('LR1',3) }}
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
  {{ scalar() }} ; INC LR1 12 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
  INC LR5 12 ; INC LR6 9 ; INC LR7 14 ;;
  SET LR9 CR0 ; SET LR10 CR0 ;;
  INC LR9 16 ; INC LR10 18 ; SET LR1 LR6 ;;
  {{ encode('LR1',3) }}
  {{ newton(1) }} {{ newton(2) }}
  SET LR4 CR0 ;; INC LR4 128 ;; INC LR4 128 ;;
  SET LR1 LR5 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
  INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ; SET LR11 CR0 ; SET LR7 CR0 ;;
  INC LR7 32 ; SET LR8 CR0 ; SET LR12 CR0 ;;
  INC LR8 27 ; INC LR12 9 ; SET LR9 LR7 ;;
  {% if k <= 2 %}SET LR10 CR0{% else %}SET LR5 LR2{% endif %} ;;
  {% if k > 2 %}ADD LR6 LR2 {{ step }} ;; DEC LR6 1 ;;{% endif %}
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
  {# Transpose staged normalized rows into the consumer's row-lane layout. #}
  SET LR8 CR0 ; SET LR9 CR0 ; SET LR11 CR0 ;; SET LR0 CR0 ; SET LR1 CR0 ;;
transpose_batch:
  SET LR10 CR0 ; SET LR12 CR0 ;;
transpose_channel:
  SET LR6 CR0 ;;
transpose_block:
  SET LR15 CR0 ;; INC LR15 2 ;;
transpose_piece:
  ADD LR4 LR8 LR12 ; SET LR2 CR0 ; SET LR3 CR0 ;; SET LR5 CR0 ; {{ scalar('ADD.FIRST','CR0') }} ;;
  BEQ LR15 CR0 piece_ready ;; ADD LR4 LR4 {{ cr.M }} ;; BEQ LR15 CR1 piece_ready ;; ADD LR4 LR4 {{ cr.M }} ;;
piece_ready:
  SET LR7 CR0 ;;
  {% if out0_d1 < 128 %}
  INC LR7 {{ out0_d1 }} ;;
  {% else %}
  INC LR7 128 ;;
  {% if out0_d1 % 128 %}
  SET LR14 CR0 ;;
  {% for b in range(((out0_d1 // 128).bit_length())-1,-1,-1) %}
  {% if not loop.first %}ADD LR14 LR14 LR14 ;;{% endif %}
  {% if (out0_d1 // 128 // (2**b)) % 2 %}INC LR14 1 ;;{% endif %}
  {% endfor %}
  BNE LR6 LR14 count_ready ;; SET LR7 CR0 ;; INC LR7 {{ out0_d1 % 128 }} ;;
count_ready:
  {% endif %}
  {% endif %}
  LD.MULT R0 LR4 {{ cr.stage }} ; DEC LR7 1 ;;
transpose_row:
  MULT.EE LR10 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR4 LR4 LR13 ; INC LR5 1 ; BGE.S LR5 LR7 transpose_end ;;
  ADDBI LRD2 1 ; LD.MULT R0 LR4 {{ cr.stage }} ; B transpose_row ;;
transpose_end:
  SET LR14 CR0 ;; INC LR14 2 ;; BEQ LR15 LR14 first_piece ;;
  SET LR14 CR0 ;; LD.MULT R0 LR14 {{ cr.tmp }} ;;
  MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD ;;
  BEQ LR15 CR1 middle_piece ;;
  INC LR14 1 ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
  MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD ;;
  ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;; B pieces_done ;;
middle_piece:
  ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR14 ;;
  LD.MULT R0 LR14 {{ cr.tmp }} ;;
  MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.SUB ; INC LR14 1 ;;
  ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR14 ;;
  DEC LR15 1 ;; B transpose_piece ;;
first_piece:
  SET LR14 CR0 ;; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR14 ;; DEC LR15 1 ;; B transpose_piece ;;
pieces_done:
  INC LR11 1 ;;
  {% macro add_const(reg,n,subtract=false) %}
  SET LR14 CR0 ;;
  {% for b in range(n.bit_length()-1,-1,-1) %}
  {% if not loop.first %}ADD LR14 LR14 LR14 ;;{% endif %}
  {% if (n // 2**b) % 2 %}INC LR14 1 ;;{% endif %}
  {% endfor %}
  {{ 'SUB' if subtract else 'ADD' }} {{ reg }} {{ reg }} LR14 ;;
  {% endmacro %}
  {{ add_const('LR8',128*k) }}
  INC LR6 1 ;;
  SET LR7 CR0 ;; INC LR7 {{ (out0_d1 + 127) // 128 }} ;; BLT.S LR6 LR7 transpose_block ;;
  {{ add_const('LR8',((out0_d1 + 127) // 128)*128*k,true) }}
  INC LR10 1 ;;
  SET LR7 CR0 ;; INC LR7 128 ;; BLT.S LR10 LR7 channel_no_wrap ;; SET LR10 CR0 ; INC LR12 1 ;; channel_no_wrap:
  INC LR9 1 ;;
  SET LR7 CR0 ;;
  {{ add_const('LR7',out0_d2) }}
  BLT.S LR9 LR7 transpose_channel ;;
  {{ add_const('LR8',out0_d1*k) }}
  SET LR9 CR0 ;; SET LR7 CR0 ;;
  {{ add_const('LR7',rows*k) }}
  BLT.S LR8 LR7 transpose_batch ;;
  HALT ;;

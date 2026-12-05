{% set q = cr.qf_crow ~ '.L' %}
{% set gq = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% macro at(reg,n) %}
 SET {{ reg }} CR0 ;;
 {% if n %}INC {{ reg }} {{ n }} ;;{% endif %}
{% endmacro %}
{% macro scalar(op='ADD',first=false,imm='CR1',fmt=q) %}
 MULT.VE LR0 {{ imm }} 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}{% if first %}.FIRST{% endif %}
{% endmacro %}
{% macro mac(slot,first=false) %}
 MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if first %}.FIRST{% endif %}
{% endmacro %}
{% set slots = ['LR0','LR3','LR4'] %}
{% macro load_parts(n,count=3) %}
 {{ at('LR1',n) }}
 {% for slot in slots[:count] %}
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} {{ slot }}{% if not loop.first %} ; INC LR1 1{% endif %} ;;
 {% endfor %}
{% endmacro %}
{% macro encode(reg,pieces,ds=full) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 {% for i in range(pieces-1) %}
 LD.MULT R0 {{ reg }} {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC {{ reg }} 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 {% endfor %}
{% endmacro %}
{% macro save(n,pieces=2) %}
 {{ at('LR1',n) }}{{ encode('LR1',pieces) }}
{% endmacro %}
{% macro average() %}
 ACTIVATE.QUANTIZE identity {{ tail if channels % 128 == 0 else full }} {{ q }} {{ cr.tmp }} LR0 ; SET LR10 CR0 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR1 ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ tail if channels % 128 == 0 else full }} {{ q }} {{ cr.tmp }} LR1 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR3 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR4 ;;
 MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
{% endmacro %}
{% macro reset_chunks() %}
 SET LR5 LR2 ; SET LR9 LR15 ;;
{% endmacro %}
{% macro store(ds) %}
 SET LR1 LR5 ;;
 ADD LR1 LR1 LR5 ;;
 ADD LR1 LR1 LR5 ;;
 ADD LR1 LR1 {{ cr.K }} ;;
 ADD LR1 LR1 {{ cr.K }} ;;
 ADD LR1 LR1 {{ cr.K }} ;;
 INC LR1 32 ;;
 {{ encode('LR1',3,ds) }}
{% endmacro %}
{% macro imm(r,n) %}
 SET {{ r }} CR0 ;;
 {% for b in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{ r }} {{ r }} {{ r }} ;;{% endif %}
 {% if (n // 2**b) % 2 %}INC {{ r }} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
{% macro weights_base(reg, beta=false) %}
 SET {{ reg }} LR12 ;;
 ADD {{ reg }} {{ reg }} LR12 ;;
 ADD {{ reg }} {{ reg }} LR12 ;;
 {% for i in range(9 if beta else 3) %}ADD {{ reg }} {{ reg }} {{ cr.K }} ;;{% endfor %}
 INC {{ reg }} 32 ;;
{% endmacro %}
 {# Convert folded constants to two e1 pieces per row for internal arithmetic. #}
 SET LR0 CR0 ; SET LR1 CR0 ;;
 {{ weights_base('LR2') }}
 SET LR3 {{ cr.K }} ;;
 {% for i in range(5) %}ADD LR3 LR3 {{ cr.K }} ;;{% endfor %}
convert_weights:
 LD.MULT R0 LR1 {{ cr.gamma }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ gq }} ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR2 ;;
 LD.MULT R0 LR2 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR2 ;;
 INC LR2 1 ; INC LR1 1 ;;
 BLT.S LR1 LR3 convert_weights ;;
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 {% for i in range(5) %}{% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;{% endfor %}
 SET LR0 CR0 ; INC LR3 128 ;;
 SET LR4 LR3 ;;
 INC LR4 128 ;;
 SET LR8 LR4 ;;
 INC LR8 128 ;;
 SET LR13 {{ cr.K }} ;;
 DEC LR13 1 ; SET LR15 CR0 ; SET LR14 CR0 ;;
 INC LR15 32 ; INC LR14 9 ;;
row_loop:
 ADD LR6 LR2 LR13 ; SET LR5 LR2 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 {% if channels % 128 %}
 BEQ LR5 LR6 sum_first_tail ;;
 {% endif %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }}{% if channels > 128 %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
 {# Reserve the last chunk for the final reduction, even when it is full. #}
 {% if channels > 256 %}
 {% if false %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR9 LR15 ; SET LR7 LR15 ;;
 {% else %}
 sum_loop:
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 BLT.S LR5 LR6 sum_loop ;;
 {% endif %}
 {% endif %}
 {% if channels > 128 %}
 {% set last_ds = tail if channels % 128 else full %}
 MULT.VE LR0 CR1 0 LR0 {{ last_ds }} {{ iq }} ; AGG.SUM LR0 {{ last_ds }}{% if channels % 128 %} ; B sum_done{% endif %} ;;
 {% endif %}
 {% if channels % 128 %}
 sum_first_tail:
 MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ tail }} ;;
 {% endif %}
sum_done:
 {{ average() }}
 {% if false %}
 {# Two mean pieces suffice for the 384-channel path. #}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; SET LR1 CR1 ; DEC LR7 1 ; SET LR5 LR2 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
 {% else %}
 {{ save(27,3) }}
 {{ reset_chunks() }}
 {{ load_parts(27) }}
 {% if channels % 128 == 0 %}
 SET LR7 LR15 ;;
 DEC LR7 1 ;;
 {% endif %}
 {% endif %}
 {% if false %}{% for chunk in range(3) %}
 LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR7 2 ;;
 {{ scalar(first=true,fmt=iq) }} ;;
 {% for slot in slots[:2] %}
 MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ; INC LR9 2 ; INC LR5 1 ;;
 {% endfor %}{% else %}
 center_loop:
 LD.MULT R0 LR5 {{ cr.in0 }} ;;
 {{ scalar(first=true,fmt=iq) }} ;;
 {% for slot in slots %}
 MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
 {% endfor %}
 {% if channels % 128 %}
 BNE LR5 LR6 center_full ;;
 {{ encode('LR9',3,tail) }}
 B variance_start ;;
 center_full:
 {{ encode('LR9',3) }}
 INC LR9 1 ; INC LR5 1 ; BLT.S LR5 LR6 center_loop ;;
 {% else %}
 {{ encode('LR9',3) }}
 INC LR9 1 ; INC LR5 1 ; BLT.S LR5 LR6 center_loop ;;
 {% endif %}
 {% endif %}
 variance_start:
 SET LR5 LR2 ; SET LR9 LR15 ; {{ scalar(first=true,imm='CR0') }}{% if false %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
 {% if false %}{% for chunk in range(3) %}
 {# The residual is retained for output; only the leading piece is squared. #}
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 2{% if chunk < 2 %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
 {% endfor %}{% else %}
 variance_loop:
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
 {% for slot in ['LR3','LR0','LR3'] %}
 MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT R0 LR9 {{ cr.tmp }}{% elif loop.last %} ; INC LR9 2 ; INC LR5 1 ; BLT.S LR5 LR6 variance_loop{% endif %} ;;
 {% endfor %}
 {% endif %}
 {{ average() }}
 SET LR1 CR0 ;; INC LR1 3 ; LD.MULT R0 LR1 {{ cr.crow }} ;;
  {{ scalar() }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  {% if false %}
   {# AAQ already rounded the seed to q; re-encoding it gives a zero residual. #}
   SET LR5 LR2 ; SET LR9 LR15 ; SET LR11 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ;;
  {% else %}
 {# Store variance and its residual while keeping the rsqrt seed resident. #}
 SET LR1 CR0 ;; INC LR1 10 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 SET LR1 LR14 ;;
  ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR1 ;;
  {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 SET LR1 CR0 ;; INC LR1 11 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 SET LR1 CR1 ;;
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR3 ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ; SET LR1 CR1 ;;
 INC LR1 3 ; LD.MULT R0 LR1 {{ cr.crow }} ;;
 DEC LR1 3 ;;
 {{ scalar(first=true) }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR3') | replace('ACC.ADD','ACC.SUB') }} ;;
 {{ mac('LR4') | replace('ACC.ADD','ACC.SUB') }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR3') | replace('ACC.ADD','ACC.SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR0',true) }} ;;
 {# Halve the relative correction, then add the seed. #}
 {{ encode('LR1',1) }}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar(first=true,imm=cr.half) }} ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR1 CR0 ;;
   {{ encode('LR1',2) }}
 {# A second Newton correction retains accuracy with the coarser e3 format. #}
 {{ load_parts(0,2) }}
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
 SET LR1 CR1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR0') }} ;;
 {{ mac('LR0') }} ;;
 MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 SET LR1 CR0 ;; INC LR1 2 ;;
 {{ encode('LR1',2) }}
 {{ at('LR1',10) }} LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ;;
 INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR8 ;;
 SET LR1 CR0 ;; INC LR1 4 ; LD.MULT R0 LR1 {{ cr.crow }} ;;
 {{ scalar(first=true) }} ;;
 {{ at('LR1',2) }} LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {% for piece in range(2) %}
 {% if piece %}INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;{% endif %}
 {% for slot in ['LR4','LR8'] %}{{ mac(slot) | replace('ACC.ADD','ACC.SUB') }} ;;{% endfor %}
 {% endfor %}
 {{ at('LR1',4) }} {{ encode('LR1',2) }}
 {{ at('LR1',4) }} LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR0',true) }} ;;
 {{ mac('LR3') }} ;;
 INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR0') }} ;;
 {{ mac('LR3') }} ;;
 {{ at('LR1',4) }} {{ encode('LR1',2) }}
 {{ at('LR1',4) }} LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar(first=true,imm=cr.half) }} ;;
 INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar(imm=cr.half) }} ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 MULT.RC.VE LR3 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 SET LR1 CR0 ;; {{ encode('LR1',2) }}
   SET LR5 LR2 ; SET LR9 LR15 ; SET LR11 CR0 ;;
   {{ load_parts(0,2) }}
   {% endif %}
 {% macro output_body() %}
 {{ weights_base('LR10') }}
 ADD LR10 LR10 LR11 ;; ADD LR10 LR10 LR11 ;;
 {% for i in range(3) %}
 {% for j in range(2) %}
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ mac('LR0',i == 0 and j == 0) }}{% if i == 0 and j == 0 %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% endif %} ;;
 {{ mac('LR3') }}{% if i == 2 and j == 1 %} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
 {% if j == 0 %}INC LR10 1 ;;{% elif i < 2 %}DEC LR10 1 ;; ADD LR10 LR10 {{ cr.K }} ;; ADD LR10 LR10 {{ cr.K }} ;;{% endif %}
 {% endfor %}
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R1 LR14 {{ cr.tmp }} ;;
 {% for i in range(2) %}
  {% for reg in ['R1','R0'] %}
 MULT.RC.VV LR8 {{ reg }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}
  {% if loop.first and i == 0 %} ; LD.MULT R0 LR1 {{ cr.tmp }}{% elif loop.last %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% endif %} ;;
  {% endfor %}
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.RC.VV LR8 R1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 MULT.RC.VV LR8 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR9 1 ;;
 {{ weights_base('LR10',true) }}
 ADD LR10 LR10 LR11 ;; ADD LR10 LR10 LR11 ;;
 {% for i in range(3) %}{% for j in range(2) %}
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ scalar() }} ;;
 {% if j == 0 %}INC LR10 1 ;;{% elif i < 2 %}DEC LR10 1 ;; ADD LR10 LR10 {{ cr.K }} ;; ADD LR10 LR10 {{ cr.K }} ;;{% endif %}
 {% endfor %}{% endfor %}
 {% if channels % 128 %}
 BNE LR5 LR6 output_full ;;
 {{ store(tail) }}
 B row_next ;;
 output_full:
 {{ store(full) }}
 INC LR5 1 ; INC LR11 1 ; B output_loop ;;
 {% else %}
 {{ store(full) }}
 INC LR5 1 ; INC LR11 1 ; BLT.S LR5 LR6 output_loop ;;
 {% endif %}
 {% endmacro %}
 output_loop:
 {{ output_body() }}
row_next:
 ADD LR2 LR6 CR1 ;;
 BLT.S LR2 LR12 row_loop ;;
 {# Transpose the staged row-major results into row lanes. #}
 {% set n = out0_d1 %}
 {% set tiles = (n + 127) // 128 %}
 {{ imm('LR4',32 + 3*((channels+127)//128)) }}
 {{ imm('LR14',n*3*((channels+127)//128)) }}
 {{ imm('LR15',out0_d0) }}
 SET LR13 {{ cr.K }} ; SET LR9 CR0 ; SET LR12 CR0 ;;
 ADD LR13 LR13 {{ cr.K }} ;;
 ADD LR13 LR13 {{ cr.K }} ;;
 INC LR12 128 ;;
transpose_batch:
 {{ imm('LR10',out0_d2) }}
 SET LR7 LR4 ; SET LR6 CR0 ;;
transpose_channel:
 SET LR8 LR7 ;;
 {{ imm('LR11',tiles) }}
transpose_tile:
 DEC LR11 1 ;;
 {% macro gather(label,count,ds) %}
 {% for p in range(3) %}
 SET LR5 LR8 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 {% if p %}INC LR5 {{ p }} ;;{% endif %}
 LD.MULT R0 LR5 {{ cr.tmp }} ;;
 {% if count > 1 %}
 MULT.EE LR6 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD2 LRD2 7 ; ADD LR5 LR5 LR13 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
 {{ imm('LR1',count - 2) }}
 {{ label }}_{{ p }}:
 MULT.EE LR6 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD2 LRD2 7 ; ADD LR5 LR5 LR13 ; ADDBI LRD2 1 ; DEC LR1 1 ; LD.MULT R0 LR5 {{ cr.tmp }} ; BNE LR1 CR0 {{ label }}_{{ p }} ;;
 {% else %}
 MULT.EE LR6 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD2 LRD2 7 ; ADD LR5 LR5 LR13 ;;
 {% endif %}
 {% if p < 2 %}
 SET LR1 CR{{ p }} ;;
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR1 ;;
 {% endif %}
 {% endfor %}
 SET LR1 CR1 ;; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar() }} ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
 {{ scalar() }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
 INC LR9 1 ;;
 {% endmacro %}
 {% if tiles > 1 and n % 128 %}BEQ LR11 CR0 transpose_tail ;;{% endif %}
 {% if tiles > 1 %}
 {{ gather('transpose_full',128,full) }}
 SET LR8 LR5 ;; DEC LR8 2 ;;
 {% if n % 128 %}B transpose_tile ;;{% else %}BNE LR11 CR0 transpose_tile ;;{% endif %}
 {% endif %}
 {% if tiles == 1 or n % 128 %}
transpose_tail:
 {{ gather('transpose_partial',(n-1)%128+1,cr.rowtail ~ '.L') }}
 {% endif %}
 INC LR6 1 ; DEC LR10 1 ;; BNE LR6 LR12 transpose_channel_next ;;
 SET LR6 CR0 ; INC LR7 3 ;;
transpose_channel_next:
 BNE LR10 CR0 transpose_channel ;;
 ADD LR4 LR4 LR14 ; DEC LR15 1 ;; BNE LR15 CR0 transpose_batch ;;
 HALT ;;

{% set q = cr.qf_gamma ~ '.L' %}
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
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; SET LR10 CR0 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR1 ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR3 ;;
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
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
 {# Transpose packed channel-major input into the final output buffer. #}
 SET LR15 LR12 ; SET LR7 CR0 ; SET LR8 CR0 ;;
 SET LR9 CR0 ; SET LR11 CR0 ;;
 {% for _ in range(rows // 255) %}INC LR11 255 ;;{% endfor %}
 {% if rows % 255 %}INC LR11 {{ rows % 255 }} ;;{% endif %}
 SET LR13 CR0 ;; INC LR13 128 ;;
 gather_row:
 SET LR4 LR8 ; SET LR12 {{ cr.K }} ;;
 gather_chunk:
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
 INC LR10 126 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
 MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR4 {{ (rows + 127) // 128 }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
 gather_element:
 MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR4 {{ (rows + 127) // 128 }} ; DEC LR10 1 ; ADDBI LRD2 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BNE LR10 CR1 gather_element ;;
 MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR4 {{ (rows + 127) // 128 }} ; ADDBI LRD2 1 ;;
 ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.out0 }} LR9 ;;
 INC LR9 1 ; DEC LR12 1 ;;
 BNE LR12 CR0 gather_chunk ;;
 INC LR7 1 ; DEC LR11 1 ;;
 BLT.S LR7 LR13 gather_next ;;
 SET LR7 CR0 ; INC LR8 1 ;;
 gather_next:
 BNE LR11 CR0 gather_row ;;
 SET LR12 LR15 ;;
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
 ADD LR6 LR2 LR13 ; SET LR5 LR2 ; LD.MULT R0 LR5 {{ cr.out0 }} ;;
 {% if channels % 128 %}
 BEQ LR5 LR6 sum_first_tail ;;
 {% endif %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }}{% if channels > 128 %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }}{% endif %} ;;
 {# Reserve the last chunk for the final reduction, even when it is full. #}
 {% if channels > 256 %}
sum_loop:
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }} ;;
 BLT.S LR5 LR6 sum_loop ;;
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
 {{ average() }}{{ save(27,3) }}
 {{ reset_chunks() }}
 {{ load_parts(27) }}
 {% if channels % 128 == 0 %}
 SET LR7 LR15 ;;
 DEC LR7 1 ;;
 {% endif %}
center_loop:
 LD.MULT R0 LR5 {{ cr.out0 }}{% if channels % 128 == 0 %} ; INC LR7 2{% endif %} ;;
 {{ scalar(first=true,fmt=iq) }} ;;
 {% for slot in slots %}
 MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last and channels % 128 == 0 %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 {% if channels % 128 %}
 BNE LR5 LR6 center_full ;;
 {{ encode('LR9',2,tail) }}
 B variance_start ;;
 center_full:
 {{ encode('LR9',2) }}
 INC LR9 1 ; INC LR5 1 ; BLT.S LR5 LR6 center_loop ;;
 {% else %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ; INC LR9 2 ; INC LR5 1 ; BLT.S LR5 LR6 center_loop ;;
 {% endif %}
variance_start:
 SET LR5 LR2 ; SET LR9 LR15 ; {{ scalar(first=true,imm='CR0') }} ;;
 variance_loop:
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
 {% for slot in ['LR3','LR0','LR3'] %}
 MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT R0 LR9 {{ cr.tmp }}{% elif loop.last %} ; INC LR9 1 ; INC LR5 1 ; BLT.S LR5 LR6 variance_loop{% endif %} ;;
 {% endfor %}
 {{ average() }}
 LD.MULT R0 LR0 {{ cr.epsilon }} ;;
 {{ scalar() }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 {# Store variance and its residual while keeping the rsqrt seed resident. #}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR1 ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR3 ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ; SET LR1 CR1 ;;
 LD.MULT R0 LR1 {{ cr.epsilon }} ;;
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
 {{ reset_chunks() }}
 SET LR11 CR0 ;;
 {{ load_parts(0,2) }}
output_loop:
 SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;
 {% for i in range(3) %}
 {{ mac('LR0',loop.first) }}{% if loop.last %} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
 {% if i < 2 %}{{ mac('LR3') }} ; LD.MULT R0 LR10 {{ cr.gamma }} ; ADD LR10 LR10 {{ cr.K }} ;;{% endif %}
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R1 LR14 {{ cr.tmp }} ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ;;
 {% for i in range(2) %}
 {% for reg in ['R1','R0'] %}
 MULT.RC.VV LR8 {{ reg }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}
 {% if loop.last and i == 0 %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% endif %} ;;
 {% endfor %}
 {% endfor %}
 INC LR9 1 ; SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.beta }} ;;
 {% for i in range(3) %}
 {{ scalar() }}{% if not loop.last %} ; ADD LR10 LR10 {{ cr.K }} ; LD.MULT R0 LR10 {{ cr.beta }}{% elif channels % 128 == 0 %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5{% endif %} ;;
 {% endfor %}
 {% if channels % 128 %}
 BNE LR5 LR6 output_full ;;
 {{ store(tail) }}
 B row_next ;;
 output_full:
 {{ store(full) }}
 INC LR5 1 ; INC LR11 1 ; B output_loop ;;
 {% else %}
 INC LR5 1 ; INC LR11 1 ; BLT.S LR5 LR6 output_loop ;;
 {% endif %}
row_next:
 ADD LR2 LR6 CR1 ;;
 BLT.S LR2 LR12 row_loop ;;
 HALT ;;

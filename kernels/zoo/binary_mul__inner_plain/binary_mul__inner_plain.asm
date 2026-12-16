{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in0_d3 % 128 == 0 %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% else %}
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endif %}
{% endmacro %}
{% if in0_d3 % 128 != 0 and (in0_d3 + 127) // 128 <= 32 and in0_d0 * in0_d1 * in0_d2 > 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
fast_group:
{% for i in range((in0_d3 + 127) // 128) %}
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if i == (in0_d3 + 127) // 128 - 1 else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }}{% if i == (in0_d3 + 127) // 128 - 1 %} ; INC LR3 1 ; BLT.S LR3 {{ cr.stream_group }} fast_group{% endif %} ;;
{% endfor %}
{% for i in range((in0_d3 + 127) // 128) %}
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if i == (in0_d3 + 127) // 128 - 1 else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1{% if i != (in0_d3 + 127) // 128 - 1 %} ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
group:
    SET LR3 CR1 ; BEQ {{ cr.chunks }} CR1 tail ;;
chunk:
    {{ row(cr.full ~ '.L') }}
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_chunk }} chunk ;;
tail:
    {{ row(cr.tail ~ '.L') }}
    INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.last_group }} group ;;
    HALT ;;
{% endif %}

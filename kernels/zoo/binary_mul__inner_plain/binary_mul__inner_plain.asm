{% macro row(ds, last=false) %}
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR4 {{ cr.s0 }} 0 LR4 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR0 1 {% if last %}; INC LR5 1 ; BLT.S LR5 {{ cr.groups }} group {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    DEC LR1 1 ; SET LR5 CR1 ;;
{% if (in0_d3 + 127) // 128 <= 32 %}
group:
{% for i in range((in0_d3 + 127) // 128) %}
    {{ row(cr.tail ~ '.L' if i == (in0_d3 + 127) // 128 - 1 else cr.full ~ '.L', i == (in0_d3 + 127) // 128 - 1) }}
{% endfor %}
    HALT ;;
{% else %}
group:
    SET LR3 CR1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
chunk:
    MULT.VE LR4 {{ cr.s0 }} 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR0 1 ; INC LR3 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ; BLT.S LR3 {{ cr.full_chunks }} chunk ;;
tail:
    MULT.VE LR4 {{ cr.s0 }} 0 LR4 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR0 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.groups }} group ;;
    HALT ;;
{% endif %}

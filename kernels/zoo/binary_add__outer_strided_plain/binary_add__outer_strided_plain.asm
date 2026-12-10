{% macro add_row(mask) %}
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR12 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR14 CR0 ; SET LR13 {{ cr.out0_d0 }} ;;
batch:
    SET LR15 {{ cr.out0_d1 }} ; SET LR10 LR14 ;;
row:
{% if (out0_d2 + 127) // 128 <= 32 %}
    SET LR12 LR10 ;;
{% for i in range((out0_d2 + 127) // 128) %}
    {{ add_row(cr.tail ~ '.L' if loop.last else 'CR15.L') }}
{% endfor %}
{% else %}
    SET LR12 LR10 ; SET LR3 {{ cr.blocks }} ;;
    DEC LR3 1 ;;
    BEQ LR3 CR0 last_chunk ;;
chunk:
    {{ add_row('CR15.L') }}
    DEC LR3 1 ;;
    BNE LR3 CR0 chunk ;;
last_chunk:
    {{ add_row(cr.tail ~ '.L') }}
{% endif %}
    ADD LR10 LR10 {{ cr.stride }} ; DEC LR15 1 ;;
    BNE LR15 CR0 row ;;
    ADD LR14 LR14 {{ cr.blocks }} ; DEC LR13 1 ;;
    BNE LR13 CR0 batch ;;
    HALT ;;

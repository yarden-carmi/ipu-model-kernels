{% if out0_d3 == 128 %}
{% macro fast(last) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR2 ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if not last %}; ADD LR1 LR1 {{ cr.stride }} ; INC LR2 1 ; INC LR9 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR9 {{ cr.rows }} fast_row{% endif %} ;;
{% endmacro %}
    SET LR12 CR0 ; SET LR11 CR0 ; SET LR2 CR0 ;;
fast_batch:
    SET LR5 LR12 ; SET LR10 CR0 ;;
fast_channel:
    SET LR1 LR5 ; SET LR9 CR1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d2 > 1 %}
fast_row:
    {{ fast(false) }}
{% endif %}
    {{ fast(true) }}
    INC LR2 1 ; ADD LR5 LR5 {{ cr.chunk_step }} ; INC LR10 1 ; BLT.S LR10 {{ cr.channels }} fast_channel ;;
    {% if out0_d0 > 1 %}INC LR12 {{ out0_d1 * out0_d2 }} ; {% endif %}INC LR11 1 ; BLT.S LR11 {{ cr.batches }} fast_batch ;;
    HALT ;;
{% else %}
    SET LR12 CR0 ; SET LR11 CR0 ; SET LR2 CR0 ;;
    INC LR3 128 ;;
batch:
    SET LR5 LR12 ; SET LR10 CR0 ;;
channel:
    SET LR1 LR5 ; SET LR9 CR0 ;;
row:
    SET LR6 LR1 ; SET LR8 CR0 ;;
chunk:
    LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR8 1 ;;
    LD.MULT R1 LR2 {{ cr.in1 }} ;;
    {% if out0_d3 % 128 %}
    BEQ LR8 {{ cr.chunks }} tail ;;
    {% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BEQ CR0 CR0 next ;;
    {% if out0_d3 % 128 %}
tail:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR3 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    {% endif %}
next:
    INC LR6 1 ; INC LR2 1 ; BLT.S LR8 {{ cr.chunks }} chunk ;;
    ADD LR1 LR1 {{ cr.stride }} ; INC LR9 1 ; BLT.S LR9 {{ cr.rows }} row ;;
    ADD LR5 LR5 {{ cr.chunk_step }} ; INC LR10 1 ; BLT.S LR10 {{ cr.channels }} channel ;;
    {% if out0_d0 > 1 %}INC LR12 {{ out0_d1 * out0_d2 * ((out0_d3 + 127) // 128) }} ; {% endif %}INC LR11 1 ; BLT.S LR11 {{ cr.batches }} batch ;;
    HALT ;;
{% endif %}

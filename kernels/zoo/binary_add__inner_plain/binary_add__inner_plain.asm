{% macro add_row(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} loop{% else %}; HALT{% endif %} ;;
{% endmacro %}
{% macro chunk(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ;;
{% endmacro %}
{% if out0_d2 % 128 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * (out0_d2 // 128) > 1 %}
loop:
    {{ add_row('CR15.L', true) }}
{% endif %}
    {{ add_row('CR15.L', false) }}
{% else %}
    SET LR1 CR0 ; SET LR2 CR0 ;;
row_loop:
    SET LR3 CR0 ;;
chunk_loop:
    BLT.S LR3 {{ cr.width_m1 }} full_chunk ;;
    {{ chunk(cr.tail ~ '.L') }}
    B chunk_done ;;
full_chunk:
    {{ chunk('CR15.L') }}
chunk_done:
    BLT.S LR3 {{ cr.width }} chunk_loop ;;
    INC LR2 1 ; BLT.S LR2 {{ cr.rows }} row_loop ;;
    HALT ;;
{% endif %}

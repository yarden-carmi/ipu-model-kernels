{% macro row(mask, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; INC LR6 1 ; LD.MULT R0 LR5 {{ cr.in0 }} {% if branch %}; INC LR7 1 ; BLT.S LR7 {{ cr.channel_bound }} loop{% endif %} ;;
{% endmacro %}
    SET LR6 {{ cr.store_start }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
loop:
{% for group in range((out0_d2 + 3) // 4) %}
    {{ row(cr.mask_last if loop.last else cr.store_mask) }}
    {{ row(cr.mask_last_second if loop.last else cr.mask_second, loop.last) }}
{% endfor %}
    HALT ;;

{# Multiply each packed channel plane by its channel scalar. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR6 {{ cr.one128 }} ;;
    SUB LR7 LR0 CR1 ;;
weight:
    LD.MULT R0 LR3 {{ cr.in1 }} ; SET LR2 CR0 ;;
    INC LR3 1 ;;
channel:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {% for group in range((in0_d2 + 7) // 8) %}
    {% for chunk in range((in0_d3 * 8 + 127) // 128) %}
    MULT.RC.VE LR0 LR2 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if chunk == (in0_d3 * 8 + 127) // 128 - 1 %}{{ cr.tail_ds if group == (in0_d2 + 7) // 8 - 1 else cr.normal_ds }}.L{% else %}CR15.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR1 1 ; INC LR7 1 {% if not (loop.last and group == (in0_d2 + 7) // 8 - 1) %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
    {% endfor %}
    {% endfor %}
    INC LR2 1 ; INC LR4 1 ;;
    BGE.S LR4 {{ cr.channels }} finish ;;
    {% if in1_d1 > 128 %}
    BLT.S LR2 LR6 channel ;;
    B weight ;;
    {% else %}
    B channel ;;
    {% endif %}
finish:
    HALT ;;

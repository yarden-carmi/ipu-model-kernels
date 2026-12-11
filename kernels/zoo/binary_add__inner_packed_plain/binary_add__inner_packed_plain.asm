    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ;;
    INC LR8 128 ;;
{% if in0_d3 >= 128 and in0_d3 % 128 == 0 and in0_d2 % 4 == 0 %}
loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR5 {{ cr.operand }} ;;
    MULT.VE LR8 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR1 1 ;;
    INC LR5 1 ; BLT.S LR5 {{ cr.last_row }} loop ;;
{% elif (in0_d3 == 32 or in0_d3 == 64) and in0_d2 % 4 == 0 %}
fast_group:
{% for slot in range(4) %}
{% if slot == 0 or (slot * in0_d3) % 128 == 0 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR4 CR0 ;;
{% endif %}
    MULT.RC.VE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR5 {{ cr.operand }} {% if slot > 0 %}; INC LR5 1{% endif %} ;;
    MULT.VE LR8 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR4 {{ in0_d3 }} {% if (slot + 1) * in0_d3 % 128 == 0 %}; INC LR1 1{% endif %} ;;
{% endfor %}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.rows }} fast_group ;;
{% elif in0_d3 == 32 or in0_d3 == 64 %}
channel:
    SET LR7 CR0 ;;
group:
{% for slot in range(4) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R1 LR5 {{ cr.operand }} ;;
    SET LR4 CR0 ;;
    INC LR4 {{ (slot * in0_d3) % 128 }} ;;
    MULT.RC.VE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR8 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; INC LR7 1 ;;
{% if slot < 3 %}
    BEQ LR7 {{ cr.height }} next_channel ;;
{% if ((slot + 1) * in0_d3) % 128 == 0 %}
    INC LR1 1 ;;
{% endif %}
{% endif %}
{% endfor %}
    INC LR1 1 ; BLT.S LR7 {{ cr.height }} group ;;
    B channel_end ;;
next_channel:
    INC LR1 1 ;;
channel_end:
    BLT.S LR5 {{ cr.rows }} channel ;;
{% else %}
    SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR11 4 ;;
scalar_channel:
    SET LR7 CR0 ;;
scalar_group:
    SET LR1 LR10 ; SET LR4 CR0 ; SET LR9 CR0 ;;
scalar_height:
    SET LR6 CR0 ; SET LR3 CR0 ;;
scalar_pixel:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ;;
    INC LR4 1 ; INC LR3 1 ; INC LR6 1 ;;
    BNE LR4 LR8 scalar_no_wrap ;;
    SET LR4 CR0 ; INC LR1 1 ;;
scalar_no_wrap:
    BEQ LR6 {{ cr.width }} scalar_end_row ;;
    BNE LR3 LR8 scalar_pixel ;;
    LD.MULT R1 LR5 {{ cr.operand }} ;;
    MULT.VE LR8 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; SET LR3 CR0 ; B scalar_pixel ;;
scalar_end_row:
    LD.MULT R1 LR5 {{ cr.operand }} ;;
    MULT.VE LR8 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; INC LR7 1 ; INC LR9 1 ;;
    BEQ LR7 {{ cr.height }} scalar_channel_end ;;
    BLT.S LR9 LR11 scalar_height ;;
    ADD LR10 LR10 {{ cr.plane }} ; B scalar_group ;;
scalar_channel_end:
    ADD LR10 LR10 {{ cr.plane }} ;;
    BLT.S LR5 {{ cr.rows }} scalar_channel ;;
{% endif %}
    HALT ;;

{% if m == 1 and k == 576 and n == 144 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ; DEC LR3 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    INC LR0 128 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    INC LR0 128 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    INC LR0 128 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
    SET LR7 {{ cr.n }} ; INC LR5 3 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR9 128 ; INC LR10 128 ; INC LR11 128 ;;
    INC LR10 128 ; DEC LR11 1 ; DEC LR6 1 ;;
init_bias:
    LD.MULT R0 LR2 {{ cr.coeff }} ; INC LR2 1 ;;
    MULT.VE LR8 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.coeff }} ; INC LR2 1 ;;
    MULT.VE LR8 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR5 {{ cr.coeff }} ; INC LR5 1 ;;
channel_dot:
{% for c in range(5) %}
{% if c == 3 %}    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% elif c == 4 %}    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% endif %}
    MULT.RC.VV {% if c < 3 %}LR{{ 8 + c }}{% else %}LR0{% endif %} R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT R0 LR5 {{ cr.coeff }} ; INC LR5 1 {% if c == 0 %}; INC LR6 1 ; DEC LR7 1{% endif %}{% if c == 4 %}; DEC LR1 2{% endif %} ;;
    MULT.RC.VV {% if c < 3 %}LR{{ 8 + c }}{% else %}LR0{% endif %} R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT R0 LR5 {{ cr.coeff }} ; INC LR5 1 {% if c == 4 %}; BNE LR6 LR11 channel_dot{% endif %} ;;
{% endfor %}
    BEQ LR7 CR0 dot_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR6 CR0 ; DEC LR5 1 ;;
    DEC LR6 1 ; SET LR11 CR0 ;;
    INC LR11 15 ; B init_bias ;;
dot_tail:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    HALT ;;
{% else %}
{% macro loadcoef() %}LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SET LR11 {{ cr.m }} ;;
row:
    SET LR2 {{ cr.out_chunks }} ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
block:
    {{ loadcoef() }} ; SET LR3 LR1 ;;
    DEC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ loadcoef() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ loadcoef() }} ;;
{% for c in range((k + 127) // 128) %}
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
    INC LR6 {{ [128, k - c * 128] | min - 2 if [128, k - c * 128] | min > 1 else 0 }} ;;
{% if [128, k - c * 128] | min > 1 %}
reduce_{{ c }}:
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ loadcoef() }} ; INC LR7 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ loadcoef() }} ; INC LR5 1 ; BLT.S LR5 LR6 reduce_{{ c }} ;;
{% endif %}
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ loadcoef() }} ; INC LR7 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if not loop.last %}; {{ loadcoef() }}{% endif %} ;;
{% endfor %}
    BNE LR2 CR1 full_block ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; B stored ;;
full_block:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
stored:
    INC LR10 1 ; DEC LR2 1 ; BNE LR2 CR1 block ;;
    ADD LR1 LR1 {{ cr.in_chunks }} ; DEC LR11 1 ; BNE LR11 CR1 row ;;
    HALT ;;
{% endif %}

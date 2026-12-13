    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR7 CR0 ;;
plane:
    SET LR4 CR0 ; SET LR9 CR0 ;;
height:
    SET LR5 CR0 ;;
tile:
    SET LR6 CR0 ;;
{% if out0_d3 <= 32 %}
{% for col in range(out0_d3) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ;;
    ADD LR2 LR2 {{ cr.input_col_step }} ; INC LR6 1 ;;
{% endfor %}
{% else %}
    SET LR8 {{ cr.lanes }} ; INC LR5 1 ;;
    BNE LR5 {{ cr.width }} count_ready ;;
    SET LR8 {{ lr.tail_count }} ;;
count_ready:
    DEC LR5 1 ;;
gather:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ;;
    INC LR6 1 ;;
    ADD LR2 LR2 {{ cr.input_col_step }} ; BNE LR6 LR8 gather ;;
{% endif %}
{% if broadcast == 'scalar' %}
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
{% else %}
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
{% endif %}
    INC LR5 1 ;;
    BEQ LR5 {{ cr.width }} last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR4 1 ; INC LR9 1 ;;
    SET LR2 LR1 ; BEQ LR9 {{ cr.height }} next_plane ;;
    BNE LR4 {{ cr.lanes }} height ;;
    SET LR4 CR0 ; INC LR1 1 ;;
    SET LR2 LR1 ; B height ;;
next_plane:
    ADD LR1 LR1 {{ lr.input_step }} ;;
    SET LR2 LR1 ; INC LR7 1 ;;
    BNE LR7 {{ lr.channels }} plane ;;
    HALT ;;

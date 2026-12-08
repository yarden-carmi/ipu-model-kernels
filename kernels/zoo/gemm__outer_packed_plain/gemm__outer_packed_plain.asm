{% macro seed() %}
    MULT.RC.VE LR11 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR7 CR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ; INC LR11 128 ; SET LR13 {{ cr.channels }} ;;
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR1 CR0 ;;
    INC LR1 127 ;;
channel:
    LD.MULT.CYCLIC LR14 {{ cr.w }} LR11 ; SET LR12 {{ cr.groups }} ; SET LR15 CR0 ;;
group:
    {{ seed() }}
    SET LR9 CR0 ; BNE LR12 CR1 full_group ;;
    INC LR9 {{ (in0_d2 - 1) % (128 // in0_d3) + 1 }} ; B group_rows ;;
full_group:
    INC LR9 {{ 128 // in0_d3 }} ;;
group_rows:
    SET LR5 LR14 ; SET LR6 {{ cr.xcount }} ; SET LR3 CR0 ;;
    SET LR2 LR15 ;;
    INC LR5 1 ;;
pixel:
    SET LR4 LR2 ; SET LR8 {{ cr.input_rows }} ;;
dot:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% for i in range(32) %}
    LD.MULT R0 LR5 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR5 1 ;;
{% if k < 288 %}
    LD.MULT R0 LR5 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR5 1 {% if loop.last %}; INC LR4 1 ; DEC LR8 1 ; BNE LR8 CR1 dot{% endif %} ;;
{% elif loop.last %}
    INC LR4 1 ; DEC LR8 1 ; BNE LR8 CR1 dot ;;
{% endif %}
{% endfor %}
    INC LR7 1 ; DEC LR6 1 ; BNE LR7 LR1 no_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
    {{ seed() }}
no_store:
    INC LR3 1 ;;
    BNE LR3 {{ cr.pack }} next_pixel ;;
    SET LR3 CR0 ; ADD LR2 LR2 {{ cr.input_rows }} ; SET LR5 LR14 ;;
    INC LR5 1 ;;
next_pixel:
    BNE LR6 CR0 pixel ;;
    BEQ LR3 CR0 row_done ;;
    ADD LR2 LR2 {{ cr.input_rows }} ;;
row_done:
    SET LR15 LR2 ; DEC LR9 1 ; BNE LR9 CR1 group_rows ;;
    BEQ LR7 CR0 group_done ;;
    BEQ LR12 CR1 final_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; B group_done ;;
final_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
group_done:
    DEC LR12 1 ; BNE LR12 CR1 group ;;
    ADD LR14 LR14 {{ cr.wstride }} ; DEC LR13 1 ; BNE LR13 CR1 channel ;;
    HALT ;;

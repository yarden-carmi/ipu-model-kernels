{% set chunks = (k + 127) // 128 %}
    SET LR0 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR9 CR0 ;;
    DEC LR13 1 ;;
batch:
    SET LR14 CR0 ;;
channel:
    SET LR2 LR12 ; SET LR10 CR0 ;;
group:
    SET LR15 {{ cr.group_pixels }} ;;
{% if out0_d2 % 2 %}
    BNE LR10 {{ cr.last_group }} group_ready ;;
    SET LR15 CR0 ;;
    INC LR15 {{ out0_d3 }} ;;
group_ready:
{% endif %}
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
pixel:
    INC LR3 1 ; SET LR8 LR14 ; SET LR5 LR2 ;;
    DEC LR5 1 ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR5 1 ;;
{% for chunk in range(chunks) %}
    LD.MULT R0 LR8 {{ cr.w }} ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; LD.MULT R0 LR8 {{ cr.w }} ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; LD.MULT R0 LR8 {{ cr.w }} ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L{% if not loop.last %} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR5 1{% endif %} ;;
{% endfor %}
    ADD LR2 LR2 {{ cr.chunks }} ; DEC LR15 1 ;;
    BEQ LR15 CR0 group_end ;;
    BNE LR3 LR1 pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ; B pixel ;;
group_end:
{% if out0_d2 % 2 %}
    BEQ LR10 {{ cr.last_group }} odd_store ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; B group_stored ;;
{% if out0_d2 % 2 %}
odd_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.odd_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ;;
{% endif %}
group_stored:
    INC LR10 1 ; BLT.S LR10 {{ cr.groups }} group ;;
    ADD LR14 LR14 {{ cr.weight_step2 }} ; INC LR11 1 ; BLT.S LR11 LR6 channel ;;
    SET LR11 CR0 ; ADD LR12 LR12 LR7 ; INC LR9 1 ; BLT.S LR9 LR4 batch ;;
    HALT ;;

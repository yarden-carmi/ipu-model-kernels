    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ; DEC LR2 1 ; SET LR4 {{ cr.heads }} ;;
head:
    SET LR5 {{ cr.m }} ; SET LR6 LR0 ;;
row:
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR9 LR1 ; SET LR10 LR3 ; SET LR11 {{ cr.reduction }}.H ;;
{% macro tile(t) %}
{% if t == 1 %}
    ADD LR9 LR1 CR1 ; SET LR10 LR3 ; SET LR11 {{ cr.reduction }}.H ;;
{% endif %}
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; DEC LR10 1 ;;
    MULT.RC.VE LR14 LR10 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR15 ; ADD LR9 LR9 LR13 ; INC LR10 1 ;;
reduce{{ t }}:
    MULT.RC.VE LR15 LR10 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR15 ; ADD LR9 LR9 LR13 ; INC LR10 1 ; DEC LR11 1 ; BGT.S LR11 CR1 reduce{{ t }} ;;
    MULT.RC.VE LR15 LR10 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 ; INC LR2 1 {{ "; ADD LR6 LR6 " ~ cr.stride ~ ".L" if t == 0 else "; DEC LR5 1" }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full if t == 0 else cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 {{ "" if t == 0 else "; BGT.S LR5 CR1 row" }} ;;
{% endmacro %}
    {{ tile(0) }}
    {{ tile(1) }}
    ADD LR1 LR1 {{ cr.stride }}.H ; DEC LR4 1 ; BEQ LR4 CR1 batch_end ;;
    BNE LR3 {{ cr.full }}.H next_offset ;;
    SET LR3 CR0 ; INC LR0 1 ; B head ;;
next_offset:
    ADD LR3 LR3 {{ cr.reduction }}.L ; B head ;;
batch_end:
    DEC LR12 1 ; SET LR4 {{ cr.heads }} ; BEQ LR12 CR1 end ;;
    ADD LR0 LR0 {{ cr.agap }} ; ADD LR1 LR1 {{ cr.bgap }} ; SET LR3 CR0 ; B head ;;
end:
    HALT ;;

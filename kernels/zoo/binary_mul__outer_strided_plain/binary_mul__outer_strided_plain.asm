    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR10 CR0 ; DEC LR1 1 ; SET LR11 CR0 ;;
    INC LR10 128 ;;
{% if in0_d1 > 1 %}
    SET LR11 {{ cr.chunks }} ;;
{% endif %}
head:
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR9 CR0 ;;
    SET LR8 CR0 ;;
token:
    ADD LR0 LR11 LR8 ; SET LR4 LR9 ; LD.MULT.CYCLIC LR13 {{ cr.in1 }} LR5 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR3 CR0 ;;
{% if out0_d3 > 1 %}
element:
    MULT.RC.VE LR5 LR4 0 LR5 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD6 7 ; ADD LR0 LR0 {{ cr.step }} ; INC LR3 1 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; ADDBI LRD6 1 ; BLT.S LR3 {{ cr.zcnt }} element ;;
{% endif %}
    MULT.RC.VE LR5 LR4 0 LR5 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD6 7 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR13 1 ; INC LR14 1 ;;
    INC LR9 1 ;;
    BNE LR9 LR10 no_wrap ;;
    SET LR9 CR0 ; INC LR8 1 ;;
no_wrap:
    BLT.S LR14 {{ cr.tokens }} token ;;
    ADD LR11 LR11 {{ cr.head_step }} ; INC LR2 1 ;;
head_wrap:
    B head_next ;;
head_next:
    BLT.S LR2 LR15 head ;;
    HALT ;;

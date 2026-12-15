    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR1 1 ;;
batch:
    SET LR6 CR0 ;;
head:
    SET LR7 CR0 ;;
column:
    ADD LR8 LR4 LR2 ; SET LR9 LR5 ;;
    SUB LR8 LR8 {{ cr.chunks }} ;;
{% for t in range((out0_d2 + 127) // 128) %}
    SET LR10 CR0 ; LD.MULT R0 LR8 {{ cr.in0 }} ; ADD LR8 LR8 {{ cr.chunks }} ;;
    DEC LR10 1 ;;
gather_{{t}}:
    MULT.EE LR9 {{ cr.coefficient }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.one }}.L ; LD.MULT R0 LR8 {{ cr.in0 }} ; ADD LR8 LR8 {{ cr.chunks }} ; INC LR10 1 ; BLT.S LR10 {{ cr.limit }} gather_{{t}} ;;
    MULT.EE LR9 {{ cr.coefficient }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.one }}.L ; INC LR10 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endfor %}
    INC.MODP2 LR5 CR1 7 ; INC LR7 1 ;;
    BNE LR5 CR0 no_wrap ;;
    INC LR2 1 ;;
no_wrap:
    BLT.S LR7 {{ cr.width }} column ;;
    INC LR6 1 ; BLT.S LR6 {{ cr.heads }} head ;;
    ADD LR4 LR4 {{ cr.plane }} ; SET LR5 CR0 ; SET LR2 CR0 ;;
    INC LR3 1 ; BLT.S LR3 {{ cr.batches }} batch ;;
    HALT ;;

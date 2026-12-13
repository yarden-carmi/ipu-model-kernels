    SET LR0 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    SET LR11 {{ cr.batches }} ; DEC LR5 1 ;;
batch:
    SET LR6 CR0 ; SET LR12 {{ cr.n }} ;;
channel:
    SET LR2 LR10 ; SET LR13 {{ cr.spatial }} ;;
position:
    SET LR4 LR6 ; SUB LR3 LR2 {{ cr.pitch }} ; SET LR7 {{ cr.k }} ;;
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% if k > 16 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
dot:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.pitch }} ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
{% if k > 16 %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
{% endif %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR7 1 ; BNE LR7 CR1 dot ;;
{% if out0_d2 % 2 and out0_d3 <= 64 %}
    BEQ LR13 CR1 last_position ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR2 1 ; DEC LR13 1 ; BNE LR13 CR1 position ;;
{% if out0_d2 % 2 and out0_d3 <= 64 %}
    B channel_done ;;
last_position:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
channel_done:
{% endif %}
    ADD LR6 LR6 {{ cr.weightstep }} ; DEC LR12 1 ; BNE LR12 CR1 channel ;;
    ADD LR10 LR10 {{ cr.batchstep }} ; DEC LR11 1 ; BNE LR11 CR1 batch ;;
    HALT ;;

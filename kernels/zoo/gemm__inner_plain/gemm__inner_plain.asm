    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    DEC LR7 1 ; DEC LR8 1 ; SET LR9 {{ cr.rows }} ;;
row:
    SET LR10 {{ cr.channels }} ; SET LR1 CR0 ;;
    DEC LR1 1 ;;
channel:
    LD.MULT.CYCLIC LR1 {{ cr.w }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.w }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR2 LR7 ;;
{% for c in range((k + 127) // 128) %}
{% set count = [128, k - c * 128] | min %}
    LD.MULT R0 LR1 {{ cr.w }} ; INC LR1 1 ; SET LR3 CR0 ;;
    LD.MULT R1 LR1 {{ cr.w }} ; INC LR1 1 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; INC LR5 127 ; DEC LR3 1 ;;
{% if count > 1 %}
    INC LR4 {{ count - 2 }} ;;
dot_{{ c }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; BLT.S LR3 LR4 dot_{{ c }} ;;
{% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
    SET LR7 LR2 ; DEC LR9 1 ; BNE LR9 CR1 row ;;
    HALT ;;

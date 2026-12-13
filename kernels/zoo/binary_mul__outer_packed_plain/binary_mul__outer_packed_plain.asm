    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 {{ cr.groups }} ; SET LR9 {{ cr.blocks }} ;;
    DEC LR7 1 ; DEC LR8 1 ; DEC LR9 1 ;;
    INC LR1 128 ; INC LR2 128 ;;
    INC LR2 128 ;;
    INC LR3 128 ;;
    INC LR3 128 ;;
    INC LR3 128 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ;;
group:
{% for block in range((4 * in0_d1 + 127) // 128) %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.c3 }} LR3 ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR4 1 ; INC LR7 1 ; {% if loop.last %}SET LR6 CR0{% else %}INC LR6 1{% endif %} ;;
{% endfor %}
    INC LR5 1 ; BLT.S LR5 LR8 group ;;
    HALT ;;

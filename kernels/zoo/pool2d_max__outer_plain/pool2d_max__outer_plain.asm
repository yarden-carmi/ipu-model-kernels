    SET LR0 CR0 ; SET LR10 CR0 ; SET LR1 CR0 ;;
    SET LR2 CR0 ;;
row:
    SET LR3 CR0 ;;
pixel:
    SET LR4 CR0 ;;
block:
{% if in0_d1 <= 128 %}
    ADD LR5 LR10 {{ cr.blocks }} ; ADD LR6 LR10 {{ cr.rowstep }} ; LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR3 1 ;;
    ADD LR7 LR6 {{ cr.blocks }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR10 2 ; INC LR1 1 ; BLT.S LR3 {{ cr.width }} pixel ;;
    ADD LR10 LR10 {{ cr.rowstep }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.height }} row ;;
    HALT ;;
{% else %}
    ADD LR5 LR10 {{ cr.blocks }} ; ADD LR6 LR10 {{ cr.rowstep }} ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    ADD LR7 LR6 {{ cr.blocks }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    INC LR4 1 ;;
{% if in0_d1 % 128 %}
    BEQ LR4 {{ cr.blocks }} last_block ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% if in0_d1 % 128 %}
    BEQ CR0 CR0 stored ;;
last_block:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endif %}
stored:
    INC LR10 1 ; INC LR1 1 ; BLT.S LR4 {{ cr.blocks }} block ;;
    ADD LR10 LR10 {{ cr.blocks }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.width }} pixel ;;
    ADD LR10 LR10 {{ cr.rowstep }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.height }} row ;;
    HALT ;;
{% endif %}

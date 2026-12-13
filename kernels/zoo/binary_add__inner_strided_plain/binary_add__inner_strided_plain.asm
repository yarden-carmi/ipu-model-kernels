    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR2 1 ;;
channel:
    SET LR6 LR3 ; SET LR7 LR4 ; SET LR8 CR0 ;;
row:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR6 LR6 {{ cr.step0 }} ; ADD LR7 LR7 LR14 ; INC LR2 1 ;;
{% if out0_d1 == 2 * in0_d1 %}
    ADD LR9 LR2 LR13 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
{% endif %}
    BLT.S LR6 {{ cr.wrap0 }} nowrap ;;
    SUB LR6 LR6 {{ cr.correction }} ;;
nowrap:
    INC LR8 1 ; BLT.S LR8 {{ cr.heightlast }} row ;;
{% if out0_d1 == 2 * in0_d1 %}
    ADD LR2 LR2 LR13 ;;
{% endif %}
    ADD LR3 LR3 LR14 ; INC LR4 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.chlast }} channel ;;
    HALT ;;

{% set ip = [1, 128 // in0_d3] | max %}
{% if broadcast == 'row' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ; SET LR3 {{ cr.rows }} ;;
    DEC LR2 1 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
row_loop:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR1 ;;
    MULT.RC.VV LR1 R0 0 LR14 {{ cr.sixtyfour }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.sixtyfour }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR0 1 ;;
    MULT.RC.VV LR3 R0 0 LR14 {{ cr.sixtyfour }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.sixtyfour }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; BLT.S LR0 {{ cr.groups }} row_loop ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ;;
channel:
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR3 LR0 ; SET LR15 CR0 ;;
pixel:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR14 ;;
{% for i in range(0, in0_d3, 8) %}
{% set n = [8, in0_d3-i] | min %}
    SET LR4 LR9 ; SET LR5 LR10 ; SET LR6 LR9 ;;
    SET LR7 LR10 ; ADDB LRD4 LR13 ;;
    MULT.RC.VE LR14 LR14 0 LR14 {{ cr.sixtyfour }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 8-n }} ; ADDBI LRD4 {{ i+n-8 }} ; ADDBI LRD6 {{ i+n-8 }} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.sixtyfour }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; ADD LR3 LR3 {{ cr.groups }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.plane }} pixel ;;
    INC LR1 1 ; INC LR12 1 ; INC LR11 1 ;;
    ADD LR13 LR13 {{ cr.rows }} ;;
    BLT.S LR11 {{ cr.pack }} nowrap ;;
    SET LR11 CR0 ; SET LR13 CR0 ; INC LR0 1 ;;
nowrap:
    BLT.S LR12 {{ cr.channels }} channel ;;
{% endif %}
    HALT ;;

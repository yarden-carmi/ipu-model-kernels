{# Gather two adjacent pixels from every channel into the packed output. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    SET LR15 CR0 ; DEC LR1 1 ;;
batch:
    SET LR13 LR15 ; SET LR12 CR0 ;;
height:
    SET LR10 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR14 CR0 ;;
width:
    SET LR3 LR13 ; SET LR9 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
channel:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR9 1 ;;
    MULT.RC.VE LR0 {% if in0_d3 == 128 %}{{ cr.fp_base }}{% elif in0_d3 == 32 or in0_d3 == 1500 %}CR1{% elif in0_d3 == 160 %}{{ cr.nx_six }}{% else %}{{ cr.nx_other }}{% endif %} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
    ADDBI LRD4 1 ; ADDBI LRD6 {{ in0_d1 }} ;;
    MULT.RC.VE LR0 {% if in0_d3 == 128 %}{{ cr.fp_base }}{% elif in0_d3 == 32 or in0_d3 == 1500 %}CR1{% elif in0_d3 == 160 %}{{ cr.nx_six }}{% else %}{{ cr.nx_other }}{% endif %} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
    ADDBI LRD4 -1 ; ADDBI LRD6 {{ 1 - in0_d1 }} ; ADD LR3 LR3 LR8 ; BLT.S LR9 {{ cr.full_lanes }}.L channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; ADDBI LRD4 2 ; INC LR10 1 ;;
    {% if in0_d3 > 128 %}
    INC.MODP2 LR14 CR1 6 ;;
    BNE LR14 CR0 width_continue ;;
    SET LR4 CR0 ; SET LR5 CR0 ; INC LR13 1 ;;
width_continue:
    {% endif %}
    BLT.S LR10 {{ cr.last }}.L width ;;
    {% if in0_d3 % 128 or in0_d3 <= 128 %} INC LR13 1 ;; {% endif %}
    INC LR12 1 ; BLT.S LR12 {{ cr.full_lanes }}.H height ;;
    ADD LR15 LR15 LR11 ; INC LR2 1 ; BLT.S LR2 {{ cr.last }}.H batch ;;
    HALT ;;

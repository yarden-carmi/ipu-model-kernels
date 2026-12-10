    {% set pack = [in0_d2, 128 // in0_d3]|min %}
    {% if in0_d3 % 16 == 0 and in0_d2 % pack == 0 and pack <= 32 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
fast_row:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR10 CR0 ;;
    {% for i in range(pack) %}
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if not loop.last %}; INC LR10 {{ in0_d3 }}{% else %}; INC LR2 1{% endif %} ;;
    {% endfor %}
    BLT.S LR2 {{ cr.src_rows }} fast_row ;;
    HALT ;;
    {% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR12 CR0 ;;
channel:
    {% if in0_d3 % 16 == 0 %}
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR10 CR0 ;;
    {% else %}
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR10 {{ cr.idx_lo }} ;;
    SET LR11 {{ cr.idx_hi }} ;;
    {% endif %}
height:
    SET LR3 LR2 ;;
    {% if in0_d3 % 16 == 0 %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR3 LR3 {{ cr.src_stride }} ;;
    {% else %}
    SET LR4 LR10 ; SET LR5 LR11 ; SET LR6 {{ cr.idx_lo }} ;;
    SET LR7 {{ cr.idx_hi }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    {% for i in range((in0_d3 + 7) // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if not loop.first %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% else %}; ADD LR3 LR3 {{ cr.src_stride }}{% endif %} ;;
    {% endfor %}
    NOP ;;
    {% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% if in0_d3 % 16 == 0 %}INC LR10 {{ in0_d3 }}{% else %}ADDBI LRD10 {{ in0_d3 }}{% endif %} ; INC LR13 1 ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.src_pack }} group_continue ;;
    {% if in0_d3 % 16 == 0 %}
    SET LR14 CR0 ; SET LR10 CR0 ;;
    {% else %}
    SET LR14 CR0 ; SET LR10 {{ cr.idx_lo }} ; SET LR11 {{ cr.idx_hi }} ;;
    {% endif %}
    INC LR2 1 ;;
group_continue:
    BLT.S LR13 {{ cr.height }} height ;;
    {% if in0_d2 % ([in0_d2, 128 // in0_d3]|min) %}
    INC LR2 1 ;;
    {% endif %}
    INC LR12 1 ;; BLT.S LR12 {{ cr.plane_total }} channel ;;
    HALT ;;
    {% endif %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR11 CR0 ; SET LR6 CR0 ;;
plane:
    SET LR10 CR0 ; SET LR12 LR2 ; SET LR6 CR0 ;;
height:
    SET LR3 LR12 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR14 CR0 ;;
    {% macro element(first) %}
    LD.MULT R0 LR3 {{ cr.in0 }} {% if not first %}; ADDBI LRD8 1{% endif %} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD8 7 ; ADD LR3 LR3 {{ cr.src_stride }} ;;
    {% endmacro %}
    {% for block in range((in0_d3 + 31) // 32) %}
    {% for i in range([32, in0_d3 - block * 32] | min) %}
    {{ element(block == 0 and i == 0) }}
    {% endfor %}
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR10 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.full }} nowrap ;;
    SET LR6 CR0 ; INC LR12 1 ;;
nowrap:
    BLT.S LR10 {{ cr.height }} height ;;
    ADD LR2 LR2 {{ cr.batch_input }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.plane_total }} plane ;;
    HALT ;;

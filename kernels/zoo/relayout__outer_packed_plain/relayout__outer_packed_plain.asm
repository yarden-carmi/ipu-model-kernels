    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ;;
plane:
    SET LR11 CR0 ; SET LR12 LR2 ;;
chunk:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ;;
lane:
    SET LR3 LR12 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    {% for block in range((in0_d3 + 31) // 32) %}
    {% for k in range(32) %}
    {% set j = block * 32 + k %}
    {% if j < in0_d3 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if j > 0 %}; ADDBI LRD6 1{% endif %} {% if j + 1 < in0_d3 %}; INC LR3 {{ in0_d2 // 128 }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0{% endif %} ;;
    {% endif %}
    {% endfor %}
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; ADDBI LRD4 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.lane_count }} lane ;;
    INC LR12 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.chunks }} chunk ;;
    ADD LR2 LR2 {{ cr.plane_stride }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.planes }} plane ;;
    HALT ;;

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ; DEC LR1 1 ;;
plane:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
element:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR9 1 ; INC LR10 1 ; INC LR11 1 ;;
    {% if in0_d3 < 128 %}
    ADDBI LRD4 1 ; ADDBI LRD6 1 ; INC LR8 1 ; BLT.S LR10 {{ cr.group_elements }} group_ok ;;
    {% else %}
    ADDBI LRD4 1 ; ADDBI LRD6 1 ; INC LR8 1 ;;
    {% endif %}
    {% if in0_d3 >= 128 %}
    BLT.S LR8 {{ cr.full }} source_ok ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    INC LR2 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
source_ok:
    {% endif %}
    {% if in0_d3 % 128 %}
    {% if in0_d3 >= 128 %}
    BLT.S LR10 {{ cr.group_elements }} group_ok ;;
    {% endif %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
group_ok:
    {% endif %}
    BLT.S LR9 {{ cr.full }} output_ok ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
output_ok:
    BLT.S LR11 {{ cr.plane_elements }} element ;;
    {% if (in0_d2 * in0_d3) % 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.output_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endif %}
    {% for i in range((4 - ((in0_d2 * in0_d3 + 127) // 128) % 4) % 4) %}
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endfor %}
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.plane_total }} plane ;;
    HALT ;;

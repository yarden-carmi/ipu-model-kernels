{% macro group(head, group) %}
{% set off = head * out0_d3 + group * 4 %}
{% if group == 0 or off % 128 == 0 %}
    SET LR0 {{ cr.indices }} ; SET LR1 {{ cr.indices }} ;;
    {% if off % 128 %}ADDBI LRD0 {{ off % 128 }} ;;{% endif %}
    {% if off // 128 %}SET LR5 LR6 ;;
    INC LR5 {{ off // 128 }} ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    {% else %}LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {% endif %}
{% endif %}
    MULT.VE LR4 {{ cr.scalar36 if out0_d3 == 36 else cr.scalar }} 0 LR4 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 4 {% if group > 0 %}; ADDBI LRD2 4{% if off % 128 != 0 %} ; ADDBI LRD0 4{% endif %}{% endif %} ;;
{% endmacro %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR11 CR0 ;;
    SET LR4 CR0 ;;
batch:
{% for head in range(out0_d1) %}
    SET LR6 LR9 ; SET LR7 CR0 ;;
pixel_{{ head }}:
    SET LR2 {{ cr.indices }} ; SET LR3 {{ cr.indices }} ;;
{% for g in range(out0_d3 // 4) %}
    {{ group(head, g) }}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.tailwidth }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; ADD LR6 LR6 {{ cr.chunks }} ; INC LR7 1 ;;
    INC LR11 1 ; BLT.S LR7 {{ cr.out0_d2 }} pixel_{{ head }} ;;
{% endfor %}
    ADD LR9 LR9 {{ cr.batchstride }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.out0_d0 }} batch ;;
    HALT ;;

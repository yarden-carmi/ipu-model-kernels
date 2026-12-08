{% if in0_d0 == 1 %}
    DEC LR2 1 ; DEC LR9 2 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
row:
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR9 row ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% else %}
{% macro half(offset) %}
    SET LR2 {{ cr.dst_lo }} ; SET LR3 {{ cr.dst_hi }} {% if offset %}; ADDBI LRD0 64{% endif %} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% for i in range(8) %}
    MULT.VE LR8 CR1 0 LR8 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 {% if not loop.first %}; ADDBI LRD0 8 ; ADDBI LRD2 16{% endif %} ;;
{% endfor %}
    SET LR0 {{ cr.src_lo }} ; SET LR1 {{ cr.src_hi }} ; SET LR2 {{ cr.dst_lo }} ;;
    SET LR3 {{ cr.dst_hi }} {% if offset %}; ADDBI LRD0 64 ; INC LR7 1{% endif %} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% for i in range(8) %}
    MULT.VE LR8 CR1 0 LR8 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 {% if loop.first %}; ADDBI LRD2 1 {% if offset %}; INC LR4 1 ; INC LR5 1{% endif %}{% else %}; ADDBI LRD0 8 ; ADDBI LRD2 16{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; SET LR0 {{ cr.src_lo }} ; SET LR1 {{ cr.src_hi }} {% if offset %}; BLT.S LR7 {{ cr.batch_step }} rows{% endif %} ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR5 {{ cr.batch_step }} ; SET LR6 CR0 ;;
    DEC LR6 1 ; SET LR8 CR0 ; SET LR7 CR0 ;;
    SET LR0 {{ cr.src_lo }} ; SET LR1 {{ cr.src_hi }} ;;
rows:
    {{ half(0) }}
    {{ half(1) }}
{% endif %}
    HALT ;;

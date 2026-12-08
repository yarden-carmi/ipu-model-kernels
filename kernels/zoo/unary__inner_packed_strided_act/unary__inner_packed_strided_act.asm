{% if in0_d0 == 1 %}
    DEC LR2 1 ; DEC LR9 2 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
row:
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR9 row ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% else %}
{% macro half(offset) %}
{% for i in range(8) %}
    MULT.VE LR8 CR1 0 LR8 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 {% if not loop.first %}; ADDBI LRD0 8 ; ADDBI LRD2 16{% elif offset %}; ADDBI LRD0 64{% endif %} {% if loop.index == 1 %}; SET LR10 {{ cr.src_lo }} ; LD.MULT R1 LR5 {{ cr.in0 }}{% elif loop.index == 2 %}; SET LR11 {{ cr.src_hi }}{% elif loop.index == 3 %}; SET LR12 {{ cr.dst_odd_lo }}{% elif loop.index == 4 %}; SET LR13 {{ cr.dst_odd_hi }}{% elif loop.last and offset %}; INC LR7 1{% endif %} ;;
{% endfor %}
{% for i in range(8) %}
    MULT.VE LR9 CR1 0 LR8 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 0 {% if not loop.first %}; ADDBI LRD10 8 ; ADDBI LRD12 16{% elif offset %}; ADDBI LRD10 64{% endif %} {% if loop.index == 1 %}; SET LR0 {{ cr.src_lo }}{% elif loop.index == 2 %}; SET LR1 {{ cr.src_hi }}{% elif loop.index == 3 %}; SET LR2 {{ cr.dst_lo }}{% elif loop.index == 4 %}; SET LR3 {{ cr.dst_hi }}{% elif loop.index == 5 and offset %}; INC LR4 1{% elif loop.index == 6 and offset %}; INC LR5 1{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 {% if offset %}; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR7 {{ cr.batch_step }} rows{% endif %} ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR5 {{ cr.batch_step }} ; SET LR6 CR0 ;;
    DEC LR6 1 ; SET LR8 CR0 ; SET LR7 CR0 ;;
    SET LR0 {{ cr.src_lo }} ; SET LR1 {{ cr.src_hi }} ; SET LR9 {{ cr.slot128 }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    SET LR2 {{ cr.dst_lo }} ; SET LR3 {{ cr.dst_hi }} ;;
rows:
    {{ half(0) }}
    {{ half(1) }}
{% endif %}
    HALT ;;

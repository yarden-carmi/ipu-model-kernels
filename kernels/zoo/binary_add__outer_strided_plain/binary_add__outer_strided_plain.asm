{# First compute the addition in the padded input row order. #}
{% macro sumrow(mask, step) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR2 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR5 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR1 {{ step }} ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ mask }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR3 ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR5 128 ; SET LR6 CR0 ; DEC LR3 1 ;;
outer:
    SET LR1 LR4 ; SET LR7 CR0 ;;
inner:
    {{ sumrow('CR15.L', 1) }}
    {{ sumrow(cr.tail112 ~ '.L', 7) }}
    INC LR7 1 ; BLT.S LR7 {{ cr.inner_limit }} inner ;;
    INC LR4 2 ; INC LR6 1 ; BLT.S LR6 {{ cr.outer_limit }} outer ;;

{# Eight logical rows occupy 16 temporary rows and 15 packed rows. #}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; DEC LR6 1 ;;
pack_group:
    SET LR8 LR5 ;;
{% set loaded = namespace(row=-1) %}
{% for r in range(15) %}
    SET LR0 {{ cr.indices0 }} ; SET LR1 {{ cr.indices1 }} ;;
    SET LR2 {{ cr.indices0 }} ; SET LR3 {{ cr.indices1 }} ;;
{% set ns = namespace(prevrow=-1, prevlane=0) %}
{% for c in range(16) %}
{% set p = r * 128 + c * 8 %}
{% set sr = (p // 240) * 2 + ((p % 240) // 128) %}
{% set sl = (p % 240) % 128 %}
{% if sr != ns.prevrow %}
{% if sr != loaded.row %}
    LD.MULT R0 LR8 {{ cr.tmp }} {% if loaded.row >= 0 %}; INC LR8 1{% endif %} ;;
{% set loaded.row = sr %}
{% endif %}
{% if c == 0 %}
{% if sl %}    ADDBI LRD0 {{ sl }} ;; {% endif %}
{% else %}
    SET LR0 {{ cr.indices0 }} ; SET LR1 {{ cr.indices1 }} ;;
{% if sl %}    ADDBI LRD0 {{ sl }} ;; {% endif %}
{% endif %}
{% endif %}
    MULT.VE LR4 CR1 0 LR4 CR15.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 {% if sr == ns.prevrow %}; ADDBI LRD0 8{% endif %}{% if c > 0 %} ; ADDBI LRD2 8{% endif %} ;;
{% set ns.prevrow = sr %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
{% endfor %}
    INC LR5 16 ; INC LR7 1 ; BLT.S LR7 {{ cr.groups_limit }} pack_group ;;
    HALT ;;

{% if pack > 1 %}
{% macro part(first, last) %}
    MULT.RC.VV LR5 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 {% if not first %}; ADDBI LRD8 -8 ; ADDBI LRD10 8 ; INC LR5 16{% endif %} ;;
    MULT.RC.VV LR5 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ; ADDBI LRD8 8 ; ADDBI LRD10 8 ;;
{% endmacro %}
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
packed_loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% for k in range(pack) %}{{ part(loop.first, loop.last) }}{% endfor %}
    ADDBI LRD8 -8 ; ADDBI LRD10 -{{ (pack - 1) * 16 + 8 }} ; SET LR5 CR0 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; BLT.S LR3 {{ cr.stream_end }} packed_loop ;;
    HALT ;;
{% elif blocks == 1 %}
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% if rows > 1 %}
stream:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.stream_end }} stream ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; HALT ;;
{% else %}
{% macro row(mask) %}
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endmacro %}
pixel:
    SET LR4 CR0 ;;
{% if blocks <= 32 %}
{% for b in range(blocks) %}
    {{ row(cr.tail if loop.last else cr.mask) }}
{% if not loop.last %}    INC LR4 1 ;;{% endif %}
{% endfor %}
{% else %}
    BGE.S LR4 {{ cr.block_end }} last ;;
block:
    {{ row(cr.mask) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.block_loop_end }} block ;;
last:
    {{ row(cr.tail) }}
{% endif %}
    INC LR5 1 ; BLT.S LR5 {{ cr.pixel_end }} pixel ;;
    HALT ;;
{% endif %}

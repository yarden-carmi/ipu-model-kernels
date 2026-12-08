{% set guard = k >= 384 and act_out0 in ['gelu', 'gelu_tanh', 'quick_gelu'] %}
{% macro chunk(label, count, limit, op) %}
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR1 CR0 ; SET LR3 CR0 ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; DEC LR3 1 ;;
{% if count > 1 %}
pair_{{ label }}:
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.{{ op }} ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.{{ op }} ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; INC LR1 1 ; BLT.S LR3 {{ limit }} pair_{{ label }} ;;
{% endif %}
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.{{ op }} ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.{{ op }} ;;
{% endmacro %}
{% macro dot(label, op='ADD') %}
    LD.MULT.CYCLIC LR11 {{ cr.b }} LR0 ; SET LR4 LR2 ; SET LR8 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.{{ op }}.FIRST ; INC LR11 1 ;;
    LD.MULT.CYCLIC LR11 {{ cr.b }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.{{ op }} ; INC LR11 1 ;;
    DEC LR4 1 ;;
{% if k >= 128 %}
    INC LR8 {{ k // 128 }} ;;
chunk_{{ label }}:
    {{ chunk(label ~ '_full', 128, cr.pair_limit, op) }}
    DEC LR8 1 ; BLT.S CR1 LR8 chunk_{{ label }} ;;
{% endif %}
{% if k % 128 %}
{% if k % 128 > 1 %}
    SET LR6 CR0 ;;
    INC LR6 {{ k % 128 - 2 }} ;;
{% endif %}
    {{ chunk(label ~ '_tail', k % 128, 'LR6', op) }}
{% endif %}
{% endmacro %}
{% macro packed_dot(label, negative) %}
    SET LR4 LR2 ; SET LR15 LR1 ; SET LR7 CR0 ;;
packed_pixel_{{ label }}:
    SET LR5 CR0 ; SET LR11 CR0 ; SET LR3 CR0 ;;
    INC LR3 128 ;;
{% if negative %}
    INC LR11 7 ;;
    INC LR5 {{ n * ((k + 127) // 128) }} ;;
    INC LR5 {{ n * ((k + 127) // 128) }} ;;
{% endif %}
    DEC LR5 1 ;;
{% for c in range(n) %}
    LD.MULT R1 LR11 {{ cr.b }} ; SET LR8 {{ cr.pitch }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.pair_limit }}.L ; INC LR11 1 ;;
    LD.MULT R1 LR11 {{ cr.b }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.pair_limit }}.L ; DEC LR11 1 ;;
    INC LR3 1 ;;
    SET LR4 LR2 ;;
    DEC LR4 1 ;;
packed_chunk_{{ label }}_{{ c }}:
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; DEC LR8 1 ; BLT.S CR1 LR8 packed_chunk_{{ label }}_{{ c }} ;;
    INC LR7 1 ;;
{% endfor %}
    ADD LR2 LR4 CR1 ; DEC LR15 1 ; BLT.S CR1 LR15 packed_pixel_{{ label }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR2 CR0 ;;
    DEC LR10 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% if i < 4 %}
    INC LR0 1 ;;
{% else %}
    SET LR0 CR0 ;;
{% endif %}
{% endfor %}
{% if n <= 4 %}
    SET LR14 CR0 ; SET LR12 LR7 ;;
    INC LR14 32 ;;
packed_batch:
    SET LR6 LR12 ;;
packed_group:
    SET LR1 LR6 ;;
    BLE.S LR6 LR14 packed_count ;;
    SET LR1 LR14 ;;
packed_count:
{% if act_out0 == 'sigmoid' %}
    SET LR13 LR2 ;;
    {{ packed_dot('negative', true) }}
    ACTIVATE.QUANTIZE relu6 {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.guard }} LR0 ; SET LR2 LR13 ;;
{% endif %}
    {{ packed_dot('positive', false) }}
{% if act_out0 == 'sigmoid' %}
    SET LR3 CR1 ; SET LR11 CR0 ;;
    INC LR11 2 ; LD.MULT.CYCLIC LR11 {{ cr.b }} LR0 ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.guard }} LR3 ; LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR3 {{ cr.guard }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
    SUB LR6 LR6 LR1 ;;
    BEQ LR6 CR0 packed_last ;;
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
    B packed_group ;;
packed_last:
    ACTIVATE.QUANTIZE generic {{ cr.packed_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
    DEC LR9 1 ; BLT.S CR1 LR9 packed_batch ;;
    HALT ;;
{% else %}
pixel:
    SET LR5 CR0 ; SET LR11 CR0 ; SET LR7 {{ cr.tiles }} ;;
    DEC LR5 1 ;;
tile:
{% if act_out0 == 'sigmoid' %}
    # Bound both tails before the generic lookup, whose positive fallback is identity.
    SET LR14 LR5 ; SET LR15 LR11 ;;
    {{ dot('negative', 'SUB') }}
    ACTIVATE.QUANTIZE relu {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.guard }} LR0 ; SET LR5 LR14 ; SET LR11 LR15 ;;
{% endif %}
{% if guard %}
    # The narrow LUT resolves the main GELU interval but cannot represent its
    # far negative tail. Classify the tail before recomputing the full sum.
    SET LR14 LR5 ; SET LR15 LR11 ;;
    {{ dot('guard') }}
    SET LR3 LR13 ;;
    INC LR3 1 ;;
    LD.MULT R0 LR3 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.guard }} LR0 ;;
    INC LR3 1 ;;
    LD.MULT R0 LR3 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR0 {{ cr.guard }} ; SET LR3 CR0 ;;
    INC LR3 128 ;;
    # At 2^26 the FP32 spacing is 8: the clipped guard rounds to 0 or 8.
    MULT.VE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.guard }} LR0 ; SET LR5 LR14 ; SET LR11 LR15 ;;
{% endif %}
    {{ dot('value') }}
{% if act_out0 == 'sigmoid' %}
    SET LR3 CR0 ;;
    INC LR3 1 ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.guard }} LR3 ; LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR3 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
{% endif %}
{% if guard %}
    # Remap the far negative tail to zero; leave the main interval unchanged.
    SET LR3 LR13 ;;
    INC LR3 3 ;;
    LD.MULT R0 LR3 {{ cr.b }} ;;
    INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR3 {{ cr.b }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
{% endif %}
    DEC LR7 1 ;;
    BEQ LR7 CR0 last_tile ;;
    ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
    ADD LR2 LR2 {{ cr.pitch }} ; DEC LR12 1 ;;
    BNE LR12 CR0 pixel ;;
    HALT ;;
{% endif %}

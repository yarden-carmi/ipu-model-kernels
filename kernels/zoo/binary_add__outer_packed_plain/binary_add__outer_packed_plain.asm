{# Both input layouts have the same physical row formula in this domain:
   the lane dimension is a multiple of 128 and the channel count is even.
   Sum along the token lanes, then transpose 128x128 tiles through
   16-token x 8-channel panels. Scratch uses e3 for extra exponent range. #}
{% macro pack_eight(group) %}
    SET LR0 LR4 ; SET LR1 LR5 ; SET LR6 CR0 ;;
    ADDBI LRD0 {{ 16 * group + 8 }} ;;
pack_{{ group }}:
    SET LR2 LR8 ; SET LR3 LR9 ; ADDBI LRD0 -8 ; LD.MULT R0 LR6 {{ cr.tile }} ;;
{% for c in range(8) %}
    MULT.VE LR15 CR1 0 LR15 CR15.L CR14.H ; ACC.RESHAPE LRD0 LRD2 0 {% if c %}; ADDBI LRD0 -8 ; ADDBI LRD2 -63{% endif %} ;;
    MULT.VE LR15 CR1 0 LR15 CR15.L CR14.H ; ACC.RESHAPE LRD0 LRD2 0 ; ADDBI LRD0 8 ; ADDBI LRD2 64 ; INC LR6 1 {% if c < 7 %}; LD.MULT R0 LR6 {{ cr.tile }}{% endif %} ;;
{% endfor %}
    INC LR7 1 ; ACTIVATE.QUANTIZE identity CR15.L CR14.H {{ cr.tile }} LR7 ; BLT.S LR6 CR14.L pack_{{ group }} ;;
{% endmacro %}

{% macro unpack_sixteen(group) %}
    SET LR0 LR4 ; SET LR1 LR5 ; SET LR6 CR0 ;;
    INC LR6 {{ 128 + 16 * group }} ; SET LR8 CR0 ;;
    INC LR8 7 ;;
unpack_{{ group }}:
    SET LR2 LR4 ; SET LR3 LR5 ; LD.MULT R0 LR6 {{ cr.tile }} ;;
{% for c in range(16) %}
    MULT.VE LR15 CR1 0 LR15 CR15.L CR14.H ; ACC.RESHAPE LRD0 LRD2 0 {% if c %}; ADDBI LRD2 8{% endif %} {% if c < 15 %}; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.tile }}{% else %}; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7{% endif %} ;;
{% endfor %}
    DEC LR6 15 ; ADD LR7 LR7 {{ cr.chunks }} ; ADDBI LRD0 8 ;;
    INC LR8 8 ; BLT.S LR8 CR14.L unpack_{{ group }} ;;
{% endmacro %}

{% macro finish_sum(prefetch) %}
    MULT.VE LR15 CR1 0 LR15 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR7 1 ; ACTIVATE.QUANTIZE identity CR15.L CR14.H {{ cr.tile }} LR7 {% if prefetch %}; ADD LR6 LR6 {{ cr.blocks }} ; LD.MULT R0 LR6 {{ cr.in0 }} ; B sum_row{% endif %} ;;
{% endmacro %}
tile:
    SET LR6 LR13 ; SET LR7 CR0 ; SET LR0 CR0 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ; DEC LR7 1 ;;
sum_row:
    MULT.VE LR15 CR1 0 LR15 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.in1 }} ; INC LR0 1 ; BEQ LR0 CR14.L sum_tail ;;
    {{ finish_sum(true) }}
sum_tail:
    {{ finish_sum(false) }}
{% for g in range(8) %}
    {{ pack_eight(g) }}
{% endfor %}
    SET LR7 LR14 ;;
{% for g in range(8) %}
    {{ unpack_sixteen(g) }}
{% endfor %}
    SET LR8 LR9 ; SET LR1 LR9 ;;
    ADDBI LRD8 -32 ;;
    SET LR9 LR1 ;;
    INC LR10 1 ; INC LR14 1 ; ADD LR13 LR13 {{ cr.chunkstep }} ;;
    BLT.S LR10 {{ cr.chunks }} tile ;;
    SET LR10 CR0 ; INC LR11 1 ; INC LR12 1 ;;
    # LR7 is one token step past the tile; subtract the chunk just completed.
    SUB LR14 LR7 {{ cr.chunks }} ;;
    INC LR14 1 ;;
    BGE.S LR14 {{ cr.rows }} done ;;
    BLT.S LR11 {{ cr.blocks }} next_block ;;
    SET LR11 CR0 ; ADD LR12 LR12 {{ cr.batchjump }} ;;
next_block:
    SET LR13 LR12 ; B tile ;;
done:
    HALT ;;

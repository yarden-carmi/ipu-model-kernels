{% macro chunk(label, limit, count, loop_chunks) %}
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR1 CR0 ; SET LR3 CR0 ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; DEC LR3 1 ;;
{% if count > 1 %}
pair_{{ label }}:
    # LR3 holds the current lane while LR1 advances for the next pair.
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; INC LR1 1 ; BLT.S LR3 {{ limit }} pair_{{ label }} ;;
{% endif %}
    # Finish without fetching past the weights for this input row.
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if loop_chunks %}; DEC LR6 1 ; BLT.S CR1 LR6 chunk_{{ label }} {% endif %};;
{% endmacro %}
{% macro dot(label) %}
    LD.MULT.CYCLIC LR11 {{ cr.b }} LR0 ; SET LR4 LR2 ; SET LR6 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR11 1 ;;
    LD.MULT.CYCLIC LR11 {{ cr.b }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ;;
    DEC LR4 1 {% if k >= 128 %}; INC LR6 {{ k // 128 }} {% endif %};;
{% if k >= 128 and k // 128 > 32 %}
chunk_{{ label }}_full:
    {{ chunk(label ~ '_full', cr.pair_limit, 128, true) }}
{% elif k >= 128 %}
{% for c in range(k // 128) %}
    {{ chunk(label ~ '_full_' ~ c, cr.pair_limit, 128, false) }}
{% endfor %}
{% endif %}
{% if k % 128 %}
{% if k % 128 > 1 %}
    SET LR6 CR0 ;;
    INC LR6 {{ k % 128 - 2 }} ;;
{% endif %}
    {{ chunk(label ~ '_tail', 'LR6', k % 128, false) }}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR2 CR0 ;;
    INC LR10 126 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% if i < 4 %}
    INC LR0 1 ;;
{% else %}
    SET LR0 CR0 ; SET LR12 {{ cr.pixels }} ;;
{% endif %}
{% endfor %}
pixel:
    SET LR5 CR0 ; SET LR11 CR0 ; SET LR7 {{ cr.tiles }} ;;
    DEC LR5 1 ;;
tile:
    {{ dot('value') }}
{% if k >= 384 %}
    SET LR8 LR13 ; SET LR14 CR0 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.result }} LR14 ; INC LR8 1 ;;
{% for i in range(3) %}
    LD.MULT R0 LR14 {{ cr.result }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.result }} LR14 ; INC LR14 1 ;;
{% endfor %}
    DEC LR14 1 ; LD.MULT R0 LR14 {{ cr.result }} ;;
{% for i in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if i < 2 %}; DEC LR14 1 ; LD.MULT R0 LR14 {{ cr.result }} {% else %}; LD.MULT R0 LR8 {{ cr.b }} ; INC LR14 4 {% endif %};;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.result }} LR14 ; INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR14 {{ cr.result }} ; SET LR3 CR0 ;;
    INC LR3 128 ;;
    MULT.VE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.result }} LR14 ;;
    SET LR3 LR14 ;;
    DEC LR3 1 ; LD.MULT R0 LR3 {{ cr.result }} ;;
{% for i in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if i < 3 %}; DEC LR3 1 ; LD.MULT R0 LR3 {{ cr.result }} {% else %}; LD.MULT R0 LR13 {{ cr.b }} {% endif %};;
{% endfor %}
{% else %}
    LD.MULT R0 LR13 {{ cr.b }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
{% if k >= 384 %}
    # Remap the far negative tail to zero; leave the main interval unchanged.
    INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.b }} ;;
    INC LR8 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.b }} LR0 ;;
    LD.MULT R0 LR14 {{ cr.result }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
{% endif %}
    INC LR10 2 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.result }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.result }} ; SET LR8 LR10 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; INC LR8 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.result }} LR8 ; DEC LR7 1 ;;
    BNE LR7 CR0 tile ;;
    ADD LR2 LR2 {{ cr.pitch }} ; DEC LR12 1 ;;
    BNE LR12 CR0 pixel ;;
    B transpose_setup ;;

transpose_setup:
    SET LR8 CR0 ; SET LR13 CR0 ; SET LR10 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR14 {{ cr.tiles }} ;;
    INC LR8 128 ; INC LR7 {{ (out0_d1 + 127) // 128 }} ;;
{% for i in range(8) %}    ADD LR14 LR14 LR14 ;; {% endfor %}
    SET LR15 CR0 ;;
    INC LR15 128 ;;
transpose_block:
    SET LR9 CR0 ; SET LR12 LR8 ;;
transpose_tile:
    SET LR11 CR0 ;;
transpose_column:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 LR12 ; SET LR5 CR0 ;;
    ADDB LRD0 LR11 ;;
transpose_gather:
    LD.MULT R0 LR4 {{ cr.result }} ;;
    MULT.VE LR6 CR1 0 LR6 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR4 LR4 {{ cr.tiles }} ; INC LR5 1 ;;
    ADDBI LRD2 1 ; ADD LR4 LR4 {{ cr.tiles }} ; BLT.S LR5 LR15 transpose_gather ;;
    SET LR4 CR0 ;;
    INC LR4 5 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.result }} LR4 ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 LR12 ;;
    SET LR5 CR0 ; INC LR4 1 ;;
transpose_low:
    LD.MULT R0 LR4 {{ cr.result }} ;;
    MULT.VE LR6 CR1 0 LR6 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR4 LR4 {{ cr.tiles }} ; INC LR5 1 ;;
    ADDBI LRD2 1 ; ADD LR4 LR4 {{ cr.tiles }} ; BLT.S LR5 LR15 transpose_low ;;
    SET LR4 CR0 ;;
    INC LR4 5 ;;
    LD.MULT R0 LR4 {{ cr.result }} ;;
    MULT.VE LR6 CR1 0 LR6 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    ADD LR10 LR10 LR7 ; INC LR11 1 ;;
    BLT.S LR11 LR5 transpose_column ;;
    INC LR12 2 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.tiles }} transpose_tile ;;
    INC LR13 1 ; ADD LR8 LR8 LR14 ; SET LR9 CR0 ;;
    SET LR10 LR13 ;;
    INC LR9 {{ out0_d0 * ((out0_d1 + 127) // 128) }} ;;
    BLT.S LR13 LR9 transpose_block ;;
    HALT ;;
    HALT ;;

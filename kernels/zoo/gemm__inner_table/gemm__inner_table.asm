{% macro chunk(label, limit, count, next_chunk) %}
    # The load and scalar selector see the incremented indices; the branch sees the old index.
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; SET LR1 LR15 ;;
{% if count > 1 %}
mac_{{ label }}:
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; INC LR1 1 ; BLT.S LR1 {{ limit }} mac_{{ label }} ;;
{% endif %}
    # Finish without fetching past the weights for this input row.
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 {% if next_chunk %}; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 {% elif k >= 384 %}; SET LR8 LR13 ; SET LR14 CR0 {% endif %};;
{% endmacro %}
{% macro dot(label) %}
    LD.MULT.CYCLIC LR11 {{ cr.b }} LR0 ; SET LR4 LR2 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.b }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; SET LR1 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% for c in range(k // 128) %}
    {{ chunk(label ~ '_full_' ~ c, cr.mac_limit, 128, c + 1 < k // 128 or k % 128 != 0) }}
{% endfor %}
{% if k % 128 %}
{% if k % 128 > 1 %}
    SET LR6 LR15 ;;
{% if k % 128 > 2 %}
    INC LR6 {{ k % 128 - 2 }} ;;
{% endif %}
{% endif %}
    {{ chunk(label ~ '_tail', 'LR6', k % 128, false) }}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ; DEC LR10 1 ;;
    DEC LR15 1 ;;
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
    # Preserve the accumulator as quantized residuals while classifying the tail.
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.guard }} LR14 ; INC LR8 1 ;;
{% for i in range(2) %}
    LD.MULT R0 LR14 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.guard }} LR14 ; INC LR14 1 ;;
{% endfor %}
    DEC LR14 1 ; LD.MULT R0 LR14 {{ cr.guard }} ;;
{% for i in range(2) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if i < 1 %}; DEC LR14 1 ; LD.MULT R0 LR14 {{ cr.guard }} {% else %}; LD.MULT R0 LR8 {{ cr.b }} ; INC LR14 4 {% endif %};;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.guard }} LR14 ; INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR14 {{ cr.guard }} ; SET LR3 LR14 ;;
    # At 2^26 the FP32 spacing is 8: the clipped guard rounds to 0 or 8.
    MULT.VE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR3 2 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.guard }} LR14 ; LD.MULT R0 LR3 {{ cr.guard }} ;;
{% for i in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if i < 2 %}; DEC LR3 1 ; LD.MULT R0 LR3 {{ cr.guard }} {% else %}; LD.MULT R0 LR13 {{ cr.b }} {% endif %};;
{% endfor %}
{% else %}
    LD.MULT R0 LR13 {{ cr.b }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX {% if k >= 384 %}; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.b }} {% endif %};;
{% if k >= 384 %}
    # Remap the far negative tail to zero; leave the main interval unchanged.
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.b }} LR0 ;;
    LD.MULT R0 LR14 {{ cr.guard }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
{% endif %}
{% if n % 128 == 0 %}
    ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; DEC LR7 1 ; BLT.S CR1 LR7 tile ;;
{% else %}
    DEC LR7 1 ;;
    BEQ LR7 CR0 last_tile ;;
    ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
{% endif %}
    ADD LR2 LR2 {{ cr.pitch }} ; DEC LR12 1 ;;
    BNE LR12 CR0 pixel ;;
    HALT ;;

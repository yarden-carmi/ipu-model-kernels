{% macro dot(label) %}
    LD.MULT.CYCLIC LR11 {{ cr.b }} LR0 ; SUB LR4 LR2 {{ cr.pitch }} ; SET LR6 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR11 1 ;;
    LD.MULT.CYCLIC LR11 {{ cr.b }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ;;
    SET LR6 CR0 ;;
    INC LR6 {{ (k - 1) % 256 }} ;;
{% for i in range((k - 1) // 256) %}
    INC LR6 255 ;;
    INC LR6 1 ;;
{% endfor %}
tap_{{ label }}:
    LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.pitch }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR6 1 ; BNE LR6 CR0 tap_{{ label }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR2 CR0 ;;
    DEC LR10 1 ; SET LR1 CR0 ; SET LR8 {{ cr.rows }} ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% if i < 4 %}
    INC LR0 1 ;;
{% else %}
    SET LR0 CR0 ;;
{% endif %}
{% endfor %}
pixel:
    SET LR5 CR0 ; SET LR11 CR0 ; SET LR7 {{ cr.tiles }} ;;
    DEC LR5 1 ;;
tile:
{% if k >= 384 %}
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
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR0 {{ cr.guard }} ; SET LR3 LR9 ;;
    # At 2^26 the FP32 spacing is 8: the clipped guard rounds to 0 or 8.
    MULT.VE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.guard }} LR0 ; SET LR5 LR14 ; SET LR11 LR15 ;;
{% endif %}
    {{ dot('value') }}
    LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
{% if k >= 384 %}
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
    DEC LR12 1 ;;
    BEQ LR12 CR0 finish ; DEC LR8 1 ;;
    BEQ LR8 CR0 next_batch ; INC LR1 1 ;;
    BNE LR1 LR9 pixel ;;
    SET LR1 CR0 ; INC LR2 1 ; B pixel ;;
next_batch:
    ADD LR2 LR2 {{ cr.batch_step }} ; SET LR1 CR0 ; SET LR8 {{ cr.rows }} ; B pixel ;;
finish:
    HALT ;;

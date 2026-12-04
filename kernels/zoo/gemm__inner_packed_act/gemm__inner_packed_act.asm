{% macro loadcoef() %}LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1{% endmacro %}
{% set packed = k <= 32 and m > 1 %}
{% macro packed_product(last) %}
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 {% if not last %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }}{% endif %} ;;
{% endmacro %}
{% if packed and in0_d2 % (128 // in0_d3) == 0 %}
    # Keep both bias rows in cyclic slots 1 and 2, and both weight rows
    # in R0/R1, for the entire output channel. Slot 0 streams activations.
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR12 128 ; INC LR13 128 ; SET LR9 {{ cr.n }} ;;
    ADD LR13 LR13 LR12 ; SET LR3 CR0 ; SET LR8 CR0 ;;
    DEC LR3 1 ; DEC LR8 1 ;;
packed_channel:
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR12 ; INC LR8 1 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR13 ; INC LR8 1 ; SET LR7 {{ cr.tiles }} ;;
    LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1 ;;
    LD.MULT R1 LR8 {{ cr.coeff }} ; INC LR8 1 ;;
packed_tile:
    MULT.RC.VE LR12 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SUB LR2 LR6 {{ cr.tiles }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }} ; DEC LR10 1 ; INC LR11 127 ;;
{% for i in range(k) %}
    {{ packed_product(loop.last) }}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; DEC LR7 1 ;;
    BNE LR7 CR0 packed_tile ;;
    DEC LR9 1 ;;
    BNE LR9 CR0 packed_channel ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    SET LR9 {{ cr.n }} ; DEC LR3 1 ;;
channel:
    SET LR6 CR0 ; SET LR7 {{ cr.tiles }} ;;
tile:
{% if packed %}
    SET LR8 LR5 ; SUB LR2 LR6 {{ cr.tiles }} ; SET LR10 CR0 ;;
    DEC LR8 1 ; DEC LR10 1 ; SET LR11 CR0 ;;
    {{ loadcoef() }} ; INC LR11 127 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ loadcoef() }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ loadcoef() }} ;;
    LD.MULT R1 LR8 {{ cr.coeff }} ; INC LR8 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }} ;;
{% for i in range(k) %}
    {{ packed_product(loop.last) }}
{% endfor %}
{% else %}
    SET LR8 LR5 ; SUB LR2 LR6 {{ cr.tiles }} ; SET LR4 {{ cr.k }} ;;
    DEC LR8 1 ;;
    {{ loadcoef() }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ loadcoef() }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }} ;;
    {{ loadcoef() }} ;;
{% if k <= 32 %}
{% for i in range(k) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ loadcoef() }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if not loop.last %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }}{% endif %} ;;
{% if not loop.last %}    {{ loadcoef() }} ;;
{% endif %}
{% endfor %}
{% else %}
reduce:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ loadcoef() }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR4 1 ;;
    BEQ LR4 CR0 finish ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }} ;;
    {{ loadcoef() }} ; B reduce ;;
finish:
{% endif %}
{% endif %}
{% if in0_d2 > (128 // in0_d3) and in0_d2 % (128 // in0_d3) != 0 %}
    BEQ LR7 CR1 last_tile ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; DEC LR7 1 ;;
    BNE LR7 CR0 tile ;;
{% if in0_d2 > (128 // in0_d3) and in0_d2 % (128 // in0_d3) != 0 %}
    B channel_end ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
channel_end:
{% endif %}
    SET LR5 LR8 ; DEC LR9 1 ;;
    INC LR5 1 ; BNE LR9 CR0 channel ;;
    HALT ;;
{% endif %}

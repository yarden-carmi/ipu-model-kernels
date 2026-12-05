{% if n == 1 and k == 32 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    INC LR1 2 ; DEC LR3 1 ;;
    LD.MULT R0 LR1 {{ cr.coeff }} ;;
    INC LR1 1 ; SET LR10 CR0 ;;
    LD.MULT R1 LR1 {{ cr.coeff }} ; SET LR11 {{ cr.tiles }} ;;
    SET LR1 CR1 ; INC LR10 4 ;;
tile_fast:
    SET LR6 LR1 ; SET LR7 {{ cr.chunks }} ;;
    DEC LR6 1 ;;
chunk_fast:
    SUB LR2 LR6 {{ cr.chunks }} ; SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR0 ;;
    DEC LR4 1 ; INC LR5 127 ; SET LR8 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.chunks }} ; INC LR8 1 ;;
{% for i in range(32) %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 {% if i == 23 %}; LD.MULT R0 LR10 {{ cr.coeff }}{% elif loop.last %}; LD.MULT R0 LR8 {{ cr.coeff }}{% elif i >= 24 %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.chunks }}{% endif %} ;;
{% if i < 24 %}
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 {% if not loop.last %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.chunks }}{% endif %} ;;
{% endif %}
{% endfor %}
{% if chunks > 1 %}
    BEQ LR7 CR1 tail_fast ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; DEC LR7 1 ; B chunk_fast ;;
tail_fast:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; ADD LR1 LR1 {{ cr.tile_stride }} ; DEC LR11 1 ;;
    BNE LR11 CR0 tile_fast ;;
    HALT ;;
{% else %}
{% macro loadcoef() %}LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1{% endmacro %}
{% macro loadinput() %}LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.chunks }}{% endmacro %}
{% macro product() %}MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% endmacro %}
{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR1 CR0 ;;
    DEC LR3 1 ; SET LR11 {{ cr.tiles }} ;;
tile:
    SET LR5 CR0 ; SET LR9 {{ cr.n }} ;;
channel:
    SET LR6 LR1 ; SET LR7 {{ cr.chunks }} ;;
chunk:
    SET LR8 LR5 ; SUB LR2 LR6 {{ cr.chunks }} ; SET LR4 {{ cr.k }} ;;
    DEC LR8 1 ;;
    {{ loadcoef() }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ loadcoef() }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ loadinput() }} ;;
    {{ loadcoef() }} ;;
{% if k <= 32 %}
{% for i in range(k) %}
    {{ product() }} ; {{ loadcoef() }} ;;
    {{ product() }} {% if not loop.last %}; {{ loadinput() }}{% endif %} ;;
{% if not loop.last %}    {{ loadcoef() }} ;;
{% endif %}
{% endfor %}
{% else %}
reduce:
    {{ product() }} ; {{ loadcoef() }} ;;
    {{ product() }} ; DEC LR4 1 ;;
    BEQ LR4 CR0 finish ;;
    {{ loadinput() }} ;;
    {{ loadcoef() }} ; B reduce ;;
finish:
{% endif %}
{% if chunks > 1 %}
    BEQ LR7 CR1 tail ;;
    {{ store(cr.full_ds) }} ; INC LR6 1 ; DEC LR7 1 ; B chunk ;;
tail:
{% endif %}
    {{ store(cr.store_ds) }} ; DEC LR9 1 ;;
    SET LR5 LR8 ;;
    INC LR5 1 ; BNE LR9 CR0 channel ;;
    ADD LR1 LR1 {{ cr.tile_stride }} ; DEC LR11 1 ;;
    BNE LR11 CR0 tile ;;
    HALT ;;
{% endif %}

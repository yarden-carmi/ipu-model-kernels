{% macro loadcoef() %}LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1{% endmacro %}
{# Use the fork's unit-stride input walk when each channel occupies one row. #}
{% macro loadinput() %}LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; {% if chunks == 1 %}INC LR2 1{% else %}ADD LR2 LR2 {{ cr.chunks }}{% endif %}{% endmacro %}
{% macro product() %}MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% endmacro %}
{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR1 CR0 ;;
    DEC LR3 1 ; SET LR11 {{ cr.tiles }} ;;
tile:
    SET LR5 CR0 ; SET LR9 {{ cr.n }} ;;
channel:
{% if chunks == 1 %}
    SET LR8 LR5 ; SET LR2 LR1 ; SET LR4 {{ cr.k }} ;;
    DEC LR8 1 ; DEC LR2 1 ;;
{% else %}
    SET LR6 LR1 ; SET LR7 {{ cr.chunks }} ;;
chunk:
    SET LR8 LR5 ; SUB LR2 LR6 {{ cr.chunks }} ; SET LR4 {{ cr.k }} ;;
    DEC LR8 1 ;;
{% endif %}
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

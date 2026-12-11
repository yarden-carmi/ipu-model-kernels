{# Output channels occupy the lanes; R0 holds a chunk of input scalars. #}
{% macro weight() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% macro mac() %}MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR3 1{% endmacro %}
{% macro chunk(count, label) %}
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ;;
{% if count == 128 %}
full_chunk:
{% endif %}
    {{ weight() }} ; SET LR3 LR12 ; DEC LR9 1 ;;
{% if count > 1 %}
{{label}}:
    {{ mac() }} ; {{ weight() }} ; BLT.S LR3 {{'LR7' if count == 128 else 'LR11'}} {{label}} ;;
{% endif %}
{% if count == 128 %}
    {{ mac() }} ; {{ weight() }} ; BEQ LR9 CR0 full_drain ;;
    {{ mac() }} ; LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; B full_chunk ;;
full_drain:
{% endif %}
    {{ mac() }} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{cr.s0_m}} ; SET LR7 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; DEC LR5 1 ; INC LR7 124 ;;
    DEC LR12 1 ;;
{% if s0_k % 128 == 2 %}
    DEC LR11 1 ;;
{% elif s0_k % 128 > 3 %}
    INC LR11 {{s0_k % 128 - 3}} ;;
{% endif %}
row:
    SET LR4 LR12 ; SET LR6 {{cr.tiles}} ;;
tile:
    LD.MULT R0 LR5 {{cr.in1}} ; INC LR5 1 ; SET LR2 LR8 ; SET LR9 {{cr.full_chunks}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; {{ weight() }} ; DEC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ;;
{% if s0_k >= 128 %}
    {{ chunk(128, 'full_lane') }}
{% endif %}
{% if s0_k % 128 %}
    {{ chunk(s0_k % 128, 'tail_lane') }}
{% endif %}
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    {{ store(cr.full) }}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
    ADD LR8 LR8 {{cr.chunks}} ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;

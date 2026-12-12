{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro weight() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% macro mac() %}MULT.RC.VE LR0 LR3 0 LR0 {{full}} {{qi}} ; ACC.ADD{% endmacro %}
{% macro lanes(label) %}
{{label}}:
    {{mac()}} ; INC LR3 1 ; {{weight()}} ; BLT.S LR3 LR7 {{label}} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; DEC LR6 1 ; BNE LR6 CR1 tile ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{cr.rows}} ; DEC LR5 1 ; DEC LR8 1 ;;
{% if s0_k % 128 == 0 %}
    SET LR7 CR0 ; SET LR11 CR0 ;;
    INC LR7 125 ; DEC LR11 1 ;;
{% endif %}
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR9 {{cr.chunks}} ;;
    {{weight()}} ;;
{% if s0_k % 128 == 0 %}
    # Carry the weight prefetch across chunk boundaries. Only the final
    # chunk drains without loading another weight row.
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; {{weight()}} ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; DEC LR9 1 ; SET LR3 LR11 ; BEQ LR9 CR1 final_lane ;;
    {{lanes('lane')}}
    {{mac()}} ; INC LR3 1 ; {{weight()}} ; B chunk ;;
    {{lanes('final_lane')}}
    {{mac()}} ; INC LR3 1 ;;
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 CR0 ; {{weight()}} ;;
    DEC LR3 1 ;;
{% if s0_k > 1 %}
{% if s0_k % 128 %}
    BEQ LR9 CR0 short_chunk ;;
{% endif %}
    INC LR7 125 ; B lane ;;
{% if s0_k % 128 %}
short_chunk:
{% if s0_k % 128 == 1 %}
    B last_lane ;;
{% else %}
    {% if s0_k % 128 == 2 %}DEC LR7 1 ;;{% elif s0_k % 128 > 3 %}INC LR7 {{s0_k % 128 - 3}} ;;{% endif %}
{% endif %}
{% endif %}
    {{lanes('lane')}}
{% endif %}
last_lane:
    {{mac()}} ; INC LR3 1 ; BNE LR9 CR0 chunk ;;
{% endif %}
    LD.MULT R0 LR5 {{cr.in1}} ; INC LR5 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{cr.qf_in1}}.L ; ACC.ADD ;;
{% if s0_n % 128 %}
    BEQ LR6 CR1 tail ;;
{% endif %}
    {{store(cr.full)}}
{% if s0_n % 128 %}
    B next_row ;;
tail:
    {{store(cr.tail)}}
next_row:
{% endif %}
    ADD LR8 LR8 {{cr.chunks}} ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;

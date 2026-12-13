{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set whole = s0_k // 128 %}
{% set tail = s0_k % 128 %}
{% macro next_weight() %}INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0{% endmacro %}
{% macro mac(extra='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; {{next_weight()}} ; INC LR3 1{{extra}} ;;
{% endmacro %}
{% macro store(size) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{size}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}
    SET LR8 CR0 ; SET LR5 CR0 ; SET LR10 {{cr.rows}} ;;
    SET LR0 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
tile:
    LD.MULT R0 LR5 {{cr.in1}} ; SET LR2 LR8 ; SET LR7 {{cr.whole}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{cr.in0}} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; {{next_weight()}} ; SET LR3 LR9 ;;
{% if whole %}
chunk:
{% for group in range(4) %}
{% for lane in range(32) %}
    {{mac(' ; DEC LR7 1' if group == 3 and lane == 30 else (' ; INC LR2 1 ; BEQ LR7 CR0 full_done' if group == 3 and lane == 31 else ''))}}
{% endfor %}
{% endfor %}
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 LR9 ; B chunk ;;
full_done:
{% if tail %}
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 LR9 ;;
{% endif %}
{% endif %}
{% if tail %}
{% if tail > 1 %}
tail_loop:
    {{mac(' ; BLT.S LR3 ' ~ cr.tail_limit ~ ' tail_loop')}}
{% endif %}
    {{mac(' ; INC LR2 1')}}
{% endif %}
    DEC LR6 1 ;;
{% if s0_n % 128 %}
    BEQ LR6 CR0 last_tile ;;
    {{store(cr.full)}}
    B tile ;;
last_tile:
    {{store(cr.tail)}}
{% else %}
    {{store(cr.full)}}
    BNE LR6 CR0 tile ;;
{% endif %}
    SET LR8 LR2 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;

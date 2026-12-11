{# The merge view reads contiguous storage, not a head permutation.
   With even d2 every packed row contributes exactly 2*d3 consecutive values. #}
{% set span = 2 * in0_d3 %}
{% set aligned = s0_k % span == 0 %}
{% set f = cr.width ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro mac(next=true) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{f}} {{qi}} ; ACC.ADD{% if next %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.w}} LR0{% endif %}
{%- endmacro %}
{% macro store(ds) %}
    MULT.VE LR0 CR1 0 LR0 {{f}} {{qr}} ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{qo}} {{cr.out0}} LR8 ; DEC LR7 1 ;;
    INC LR8 1 ; B tile ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    SET LR12 CR0 ; SET LR14 {{cr.s0_m}} ;;
{% if aligned %}
    DEC LR12 1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
{% endif %}
row:
    SET LR1 CR0 ; SET LR7 {{cr.tiles}} ;;
tile:
    BEQ LR7 CR0 next_row ;;
    SET LR2 LR12 ; SET LR4 {{cr.steps}} ; LD.MULT R0 LR1 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{f}} {{qi}} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.w}} LR0 ;;
{% if aligned %}
    SET LR3 LR9 ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.in0}} ; B lane ;;
chunk:
    SET LR3 LR9 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.w}} LR0 ;;
lane:
    {{mac()}} ; INC LR3 1 ; BLT.S LR3 {{cr.last_before}} lane ;;
    DEC LR4 1 ; BEQ LR4 CR1 last ;;
    {{mac(false)}} ; INC LR3 1 ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.in0}} ; B chunk ;;
{% else %}
    SET LR3 LR10 ; LD.MULT R0 LR2 {{cr.in0}} ;;
    DEC LR3 1 ; DEC LR4 1 ;;
lane:
    BEQ LR4 CR0 last ;;
    {{mac()}} ; INC LR3 1 ; DEC LR4 1 ;;
    BLT.S LR3 {{cr.last_lane}} lane ;;
    INC LR2 1 ; SET LR3 CR0 ; LD.MULT R0 LR2 {{cr.in0}} ;;
    DEC LR3 1 ; B lane ;;
{% endif %}
last:
    {{mac(false)}} ; INC LR3 1 ; INC LR1 1 ; LD.MULT R0 LR8 {{cr.in1}} ;;
{% if not aligned %}
    BLT.S LR3 {{cr.last_lane}} store_tile ;;
    SET LR3 CR0 ; DEC LR3 1 ; INC LR2 1 ;;
store_tile:
{% endif %}
{% if s0_n % 128 and s0_n > 128 %}
    BEQ LR7 CR1 tail ;;
    {{store(f)}}
tail:
{% endif %}
    {{store(cr.width ~ '.H' if s0_n % 128 else f)}}
next_row:
    SET LR12 LR2 ; DEC LR14 1 ;;
{% if not aligned %}
    SET LR10 LR3 ; INC LR10 1 ;;
{% endif %}
    BNE LR14 CR0 row ;;
    HALT ;;

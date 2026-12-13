{# Keep the two-digit scalar-broadcast GEMM, reading K directly along the input lanes. #}
{% set f = cr.full ~ '.L' %}
{% set h = cr.full ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act_out0 = act_out0 | default('identity') %}
{% set act_out1 = act_out1 | default('identity') %}
{% set act_out2 = act_out2 | default('identity') %}
{% macro weight() %}INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endmacro %}
{% macro chunk(count, tag) %}
    SET LR7 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR9 CR0 ;;
    INC LR2 1 ; DEC LR7 1 ; INC LR9 {{ count - 1 }} ;;
{{ tag }}_tap:
    MULT.RC.VE LR0 LR7 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; {{ weight() }} ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; {{ weight() }} ; BLT.S LR7 LR9 {{ tag }}_tap ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR8 LR15 ;;
row:
    SET LR4 CR0 ; SET LR11 CR0 ;;
    DEC LR4 1 ; INC LR11 {{ (n+127)//128 }} ;;
tile:
    SET LR2 LR6 ; {{ weight() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; {{ weight() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; {{ weight() }} ;;
{% if k >= 128 %}
    SET LR10 CR0 ;;
    INC LR10 {{ k//128 }} ;;
full_chunk:
    {{ chunk(128, 'full') }}
    DEC LR10 1 ;;
    BNE LR10 CR0 full_chunk ;;
{% endif %}
{% if k % 128 %}
    {{ chunk(k%128, 'partial') }}
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ f }} {{ qo }} {{ cr.out0 }} LR5 ; DEC LR4 1 ; DEC LR11 1 ;;
    INC LR5 1 ; BNE LR11 CR0 tile ;;
    SET LR6 LR2 ; DEC LR8 1 ;;
    BNE LR8 CR0 row ;;

{# Read cache rows directly, reserving the last slot of each head for the projection. #}
{% macro copy(tag, count, packed, src, dst, qin, qout, ds, act) %}
{% if count %}
    SET LR9 {{ 'LR14' if packed else 'LR13' }} ; LD.MULT R0 LR1 {{ src }} ; DEC LR2 1 ;;
{% for final in ([false,true] if count > 1 else [true]) %}
{% if not final %}
    DEC LR9 2 ;;
{{ tag }}_copy:
{% endif %}
{% if packed %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qin }}.L ; ACC.STRIDE 64 off on LR0 ; ADD LR1 LR1 LR8 ; LD.MULT R0 LR1 {{ src }} ;;
{% set acc = 'ACC.STRIDE 64 off on LR12' %}
{% else %}
{% set acc = 'ACC.ADD.FIRST' %}
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qin }}.L ; {{ acc }} ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qout }}.L {{ dst }} LR2 ; ADD LR1 LR1 LR8 ; INC LR2 1{% if not final %} ; LD.MULT R0 LR1 {{ src }} ; DEC LR9 1 ; BNE LR9 CR0 {{ tag }}_copy{% endif %} ;;
{% endfor %}
    INC LR2 1 ;;
{% endif %}
{% endmacro %}

{# Alternate the low/high 64-lane slices of each projection row. #}
{% macro cache(tag, packed, batches, heads, length, projection, src, dst, qin, qout, act) %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR3 {{ projection//128 }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR10 64 ; INC LR11 {{ batches*heads }} ; SET LR12 CR0 ;;
    INC LR12 2 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR8 1 ;;
{{ tag }}_head:
{% for j in range(2) %}
{% set half = (projection//64+j)%2 %}
    {{ copy(tag ~ j, length//2 if packed else length, packed, src, dst, qin, qout, f if packed else h, act) }}
{% if packed and length%2 %}
    LD.MULT R0 LR1 {{ src }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qin }}.L ; ACC.STRIDE 64 off on LR0 ; INC LR1 1 ; LD.MULT.CYCLIC LR3 {{ cr.out0 }} LR0 ;;
    MULT.RC.VE {{ 'LR10' if half else 'LR0' }} CR1 0 LR0 {{ f }} {{ qo }} ; ACC.STRIDE 64 off on LR12 ;;
{% else %}
    LD.MULT.CYCLIC LR3 {{ cr.out0 }} LR0 ;;
    MULT.RC.VE {{ 'LR10' if half else 'LR0' }} CR1 0 LR0 {{ f }} {{ qo }} ; ACC.ADD.FIRST ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act }} {{ f if packed and length%2 else h }} {{ qout }}.L {{ dst }} LR2 ; DEC LR11 1 ;;
    BEQ LR11 CR0 {{ tag }}_done ;;
    INC LR2 1 ; INC LR7 1{% if half %} ; INC LR3 1{% endif %}{% if j %} ; B {{ tag }}_head{% endif %} ;;
{% endfor %}
{{ tag }}_done:
{% endmacro %}
    {{ cache('key', false, out1_d0, out1_d1, out1_d2-1, n//3, cr.in1, cr.out1, cr.qf_in1, cr.qf_out1, act_out1) }}
    {{ cache('value', true, out2_d0, out2_d1, out2_d2-1, 2*n//3, cr.in2, cr.out2, cr.qf_in2, cr.qf_out2, act_out2) }}
    HALT ;;

{# The merge is contiguous in stored element order. Even d2 makes every
   physical input row contribute exactly span consecutive elements. #}
{% set span = 2 * in0_d3 %}
{% set aligned = s0_k % span == 0 %}
{% set f = cr.width ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set tiles = (s0_n + 127) // 128 %}
{% set unroll = tiles <= 4 %}
{% macro mac(ds, next=true) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ds}} {{qi}} ; ACC.ADD{% if next %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.w}} LR0{% endif %}
{%- endmacro %}
{% macro store(ds) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{qr}} ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{qo}} {{cr.out0}} LR8 {% if not unroll %}; DEC LR7 1{% endif %} ;;
    INC LR8 1 ; INC LR5 1 {% if not unroll %}; B tile{% endif %} ;;
{% endmacro %}
{% macro compute(tag, ds) %}
    SET LR2 LR12 ; SET LR4 {{cr.steps}} ; LD.MULT R0 LR1 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.w}} LR0 ;;
{% if aligned %}
    SET LR3 LR9 ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.in0}} ; B lane_{{tag}} ;;
chunk_{{tag}}:
    SET LR3 LR9 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.w}} LR0 ;;
lane_{{tag}}:
    {{mac(ds)}} ; INC LR3 1 ; BLT.S LR3 {{cr.last_before}} lane_{{tag}} ;;
    DEC LR4 1 ; BEQ LR4 CR1 last_{{tag}} ;;
    {{mac(ds, false)}} ; INC LR3 1 ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.in0}} ; B chunk_{{tag}} ;;
{% else %}
    SET LR3 LR10 ; LD.MULT R0 LR2 {{cr.in0}} ;;
    DEC LR3 1 ; DEC LR4 1 ;;
lane_{{tag}}:
    BEQ LR4 CR0 last_{{tag}} ;;
    {{mac(ds)}} ; INC LR3 1 ; DEC LR4 1 ;;
    BLT.S LR3 {{cr.last_lane}} lane_{{tag}} ;;
    INC LR2 1 ; SET LR3 CR0 ; LD.MULT R0 LR2 {{cr.in0}} ;;
    DEC LR3 1 ; B lane_{{tag}} ;;
{% endif %}
last_{{tag}}:
    {{mac(ds, false)}} ; INC LR3 1 ; INC LR1 1 ; LD.MULT R0 LR5 {{cr.in1}} ;;
{% if not aligned %}
    BLT.S LR3 {{cr.last_lane}} store_{{tag}} ;;
    SET LR3 CR0 ; DEC LR3 1 ; INC LR2 1 ;;
store_{{tag}}:
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    SET LR12 CR0 ; SET LR14 {{cr.s0_m}} ;;
    SET LR6 CR0 ; SET LR5 CR0 ; SET LR11 {{cr.out0_d1}} ;;
{% if aligned %}
    DEC LR12 1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
{% endif %}
row:
{% if unroll %}
    SET LR1 CR0 ;;
{% for t in range(tiles) %}
    {% set ds = cr.width ~ '.H' if loop.last else f %}
    {{compute(t, ds)}}
    {{store(ds)}}
{% endfor %}
{% else %}
    SET LR1 CR0 ; SET LR7 {{cr.tiles}} ;;
tile:
    BEQ LR7 CR0 next_row ;;
    {{compute('all', f)}}
{% if s0_n % 128 and s0_n > 128 %}
    BEQ LR7 CR1 tail ;;
    {{store(f)}}
tail:
{% endif %}
    {{store(cr.width ~ '.H' if s0_n % 128 else f)}}
{% endif %}
next_row:
    SET LR12 LR2 ; DEC LR14 1 ;;
{% if not aligned %}
    SET LR10 LR3 ; INC LR10 1 ;;
{% endif %}
    BEQ LR14 CR0 done ;;
    # Patches read spatial position token*out0_d0 + group.
    ADD LR5 LR5 LR15 ; DEC LR11 1 ; BNE LR11 CR1 row ;;
    ADD LR6 LR6 {{cr.tiles}} ; SET LR11 {{cr.out0_d1}} ;;
    SET LR5 LR6 ; B row ;;
done:
    HALT ;;

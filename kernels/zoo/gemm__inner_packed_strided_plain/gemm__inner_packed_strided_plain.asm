{# Output channels occupy lanes. Stream tap vectors against scalar lanes
   of the packed input, and add the patch row before the only store. #}
{% set aligned = s0_k % (2 * in0_d3) == 0 %}
{% macro mac(half, next=true) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.width}}.{{half}} {{cr.qf_in0}}.L ; ACC.ADD{% if next %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.w}} LR0{% endif %}
{%- endmacro %}
{% macro compute(tag, half) %}
    SET LR2 LR12 ; SET LR4 {{cr.steps}} ; LD.MULT R0 LR1 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.width}}.{{half}} {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.w}} LR0 ;;
{% if aligned %}
    SET LR3 LR9 ; LD.MULT R0 LR2 {{cr.in0}} ; B lane_{{tag}} ;;
chunk_{{tag}}:
    SET LR3 LR9 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.w}} LR0 ;;
lane_{{tag}}:
    {{mac(half)}} ; INC LR3 1 ; BLT.S LR3 {{cr.last_before}} lane_{{tag}} ;;
    DEC LR4 1 ; INC LR2 1 ; BEQ LR4 CR1 last_{{tag}} ;;
    {{mac(half, false)}} ; INC LR3 1 ; LD.MULT R0 LR2 {{cr.in0}} ; B chunk_{{tag}} ;;
{% else %}
    SET LR3 LR10 ; LD.MULT R0 LR2 {{cr.in0}} ; DEC LR4 1 ;;
    DEC LR3 1 ;;
lane_{{tag}}:
    BEQ LR4 CR0 last_{{tag}} ;;
    {{mac(half)}} ; INC LR3 1 ; DEC LR4 1 ; BLT.S LR3 LR13 lane_{{tag}} ;;
    INC LR2 1 ; SET LR3 LR9 ; LD.MULT R0 LR2 {{cr.in0}} ; B lane_{{tag}} ;;
{% endif %}
last_{{tag}}:
    {{mac(half, false)}} ; INC LR3 1 ; INC LR1 1 ; LD.MULT R0 LR5 {{cr.in1}} ;;
{% if not aligned %}
    BLT.S LR3 {{cr.last_lane}} input_ready_{{tag}} ;;
    SET LR3 LR9 ; INC LR2 1 ;;
input_ready_{{tag}}:
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{cr.width}}.{{half}} {{cr.qf_in1}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.width}}.{{half}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
    INC LR8 1 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    SET LR12 CR0 ; SET LR14 {{cr.s0_m}} ; SET LR9 CR0 ;;
    SET LR6 CR0 ; SET LR5 CR0 ; SET LR11 {{cr.out0_d1}} ;;
    DEC LR9 1 ;;
{% if not aligned %}
    SET LR13 {{cr.last_lane}} ;;
    DEC LR13 1 ;;
{% endif %}
row:
    SET LR1 CR0 ;;
{% set tiles = (s0_n + 127) // 128 %}
{% if tiles <= 4 %}
{% for t in range(tiles) %}
    {{compute(t, 'H' if loop.last else 'L')}}
{% endfor %}
{% else %}
    SET LR7 {{cr.tiles}} ;;
tile:
    {{compute('full', 'L')}}
    DEC LR7 1 ;;
    BNE LR7 CR1 tile ;;
    {{compute('tail', 'H')}}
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

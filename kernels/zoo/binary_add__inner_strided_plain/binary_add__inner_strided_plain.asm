{# Gather the strided view into the accumulator in output-lane order,
   then add the corresponding contiguous row of in1. #}
{% set blocks = (in0_d2 + 127) // 128 %}
{% set rem = (in0_d0 * in0_d1) % in0_d2 %}
{% set tail = out0_d2 % 128 %}
{% macro advance(target) %}
{% if rem %}
    INC LR2 {{ rem }} ; ADD LR3 LR3 {{ cr.source_stride }} ;;
    BLT.S LR2 {{ cr.source_depth }} {{ target }} ;;
    SUB LR2 LR2 {{ cr.source_depth }} ; INC LR3 {{ blocks }} ;;
{% else %}
    ADD LR3 LR3 {{ cr.source_stride }} ;;
{% endif %}
{% endmacro %}
{% macro finish_row(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    INC LR7 128 ;;
outer:
    SET LR8 LR10 ; SET LR9 LR11 ; SET LR12 CR0 ;;
plane:
    SET LR2 LR8 ; SET LR3 LR9 ; SET LR13 {{ cr.full_rows }} ;;
row:
    SET LR4 CR0 ;;
{% if tail %}
    {% if out0_d2 >= 128 %}
    SET LR15 CR0 ;;
    INC LR15 127 ; BNE LR13 CR0 locate ;;
    {% endif %}
    SET LR15 CR0 ;;
    {% if tail > 1 %}INC LR15 {{ tail - 1 }} ;;{% endif %}
{% else %}
    SET LR15 CR0 ;;
    INC LR15 127 ;;
{% endif %}
locate:
    SET LR5 LR2 ; SET LR6 LR3 ;;
{% if 1 < blocks <= 32 %}
    {% for block in range(blocks - 1) %}
    BLT.S LR5 LR7 load_row ;;
    DEC LR5 128 ; INC LR6 1 ;;
    {% endfor %}
load_row:
{% elif blocks > 32 %}
normalize:
    BLT.S LR5 LR7 load_row ;;
    DEC LR5 128 ; INC LR6 1 ; B normalize ;;
load_row:
{% endif %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; BEQ LR4 LR15 add_row ;;
    INC LR4 1 ;;
    {{ advance('locate') }}
    B locate ;;
add_row:
    LD.MULT R0 LR1 {{ cr.in1 }} {% if tail and out0_d2 >= 128 %}; BEQ LR13 CR0 store_tail{% endif %} ;;
{% if out0_d2 >= 128 %}
    {{ finish_row('CR15.L') }}
    DEC LR13 1 ;;
{% if not tail %}
    BEQ LR13 CR0 next_plane ;;
{% endif %}
    B step_row ;;
{% endif %}
{% if tail %}
store_tail:
    {{ finish_row(cr.tail ~ '.L') }}
    B next_plane ;;
{% endif %}
step_row:
    {# Advance to the first source element of the next output row. #}
    {{ advance('row') }}
    B row ;;
next_plane:
    INC LR12 1 ;;
    BEQ LR12 {{ cr.source_width }} next_outer ;;
    INC LR8 {{ in0_d0 }} ;;
wrap_plane:
    BLT.S LR8 {{ cr.source_depth }} plane ;;
    SUB LR8 LR8 {{ cr.source_depth }} ; INC LR9 {{ blocks }} ; B wrap_plane ;;
next_outer:
    INC LR14 1 ;;
    BEQ LR14 {{ cr.outer_count }} done ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.source_depth }} outer ;;
    SET LR10 CR0 ; INC LR11 {{ blocks }} ; B outer ;;
done:
    HALT ;;

{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.store_ds ~ '.L' %}
{% set tail = cr.store_ds ~ '.H' %}
{% set left = padding > 0 %}
{% set right = kw - 1 > padding %}
{% set vector = kw - 1 - padding <= 3 and (stride == 1 or out0_d3 <= 64) %}
{% set decimate = vector and stride == 2 %}
{% macro off(r,n) %}
{% if n %}{{ 'INC' if n > 0 else 'DEC' }} {{r}} {{n|abs}} ;;{% endif %}
{% endmacro %}
{% macro bias(acc, args) %}
    SET LR9 LR3 ; LD.MULT R0 LR9 {{cr.weights}} ;;
    MULT.EE LR0 CR1 0 LR0 {{full}} {{qi}} ; {{acc}}.FIRST {{args}} ; LD.MULT R0 LR9 {{cr.weights}} ; INC LR9 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{full}} {{qi}} ; {{acc}} {{args}} ; SET LR7 LR5 ; INC LR9 1 ;;
{% endmacro %}
{% macro scan(tag) %}
    {{ bias('ACC.ADD', '') }}
ky_{{tag}}:
    BLT.S LR7 CR0 skip_{{tag}} ;;
    BGE.S LR7 {{cr.input_bounds}}.L skip_{{tag}} ; SET LR10 LR7 ;;
    {# LR8 names input chunk LR6 of this scanline. #}
    ADD LR8 LR4 LR6 ;;
    {% for i in range(8) %}
    {% if ((in0_d3 + 127)//128 // 2**i) % 2 %}ADD LR8 LR8 LR10 ;;{% endif %}
    {% if (in0_d3 + 127)//128 >= 2**(i+1) %}ADD LR10 LR10 LR10 ;;{% endif %}
    {% endfor %}
    SET LR10 CR0 ;;
ci_{{tag}}:
    {% if left and in0_d3 > 128 %}
    BEQ LR6 CR0 no_left_{{tag}} ; SUB LR13 LR8 CR1 ;;
    LD.MULT.CYCLIC LR13 {{cr.in0}} LR0 ; B left_ready_{{tag}} ;;
no_left_{{tag}}:
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR0 ;;
left_ready_{{tag}}:
    {% endif %}
    {% if right and in0_d3 > 128 %}
    ADD LR13 LR6 CR1 ; ADD LR15 LR8 CR1 ;;
    BGE.S LR13 {{cr.pitch}}.L no_right_{{tag}} ;;
    LD.MULT.CYCLIC LR15 {{cr.in0}} LR12 ; B right_ready_{{tag}} ;;
no_right_{{tag}}:
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR12 ;;
right_ready_{{tag}}:
    {% endif %}
    {% if stride * ((out0_d3+127)//128) > (in0_d3+127)//128 %}
    BGE.S LR6 {{cr.pitch}}.L no_main_{{tag}} ;;
    {% endif %}
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR11 {% if stride * ((out0_d3+127)//128) > (in0_d3+127)//128 %}; B main_ready_{{tag}}{% endif %} ;;
    {% if stride * ((out0_d3+127)//128) > (in0_d3+127)//128 %}
no_main_{{tag}}:
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR11 ;;
main_ready_{{tag}}:
    {% endif %}
    LD.MULT R0 LR9 {{cr.weights}} ; SET LR15 CR0 {% if padding == 1 %}; SUB LR13 LR11 CR1 ; SET LR14 CR1{% else %}; SET LR13 LR11 ; SET LR14 CR0{% endif %} ;;
    {% if padding > 1 %}DEC LR13 {{padding}} ; INC LR14 {{padding}} ;;{% endif %}
    {% for x in range(kw) %}
    {% set mask = (x-padding)%2 if decimate and in0_d3 <= 128 else 0 %}
    MULT.RC.VE LR13 LR15 {{mask}} {{'LR14' if in0_d3 <= 128 else 'LR0'}} {{full}} {{qi}} ; ACC.ADD ; {% if loop.first %}INC LR9 1 ; INC LR10 1 ; LD.MULT R1 LR9 {{cr.weights}}{% else %}DEC LR15 127 ; INC LR13 1 ; DEC LR14 1{% endif %} ;;
    MULT.RC.VE LR13 LR15 {{mask}} {{'LR14' if in0_d3 <= 128 else 'LR0'}} {{full}} {{qi}} ; ACC.ADD ; INC LR15 128 {% if loop.last and not decimate %}; INC LR9 1 ; ADD LR8 LR8 {{cr.plane_rows}} ; BLT.S LR10 {{cr.channels}}.L ci_{{tag}}{% elif loop.last %}; INC LR9 1 ; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% if decimate %}
    SET LR13 LR11 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    {% if padding %}DEC LR13 {{padding}} ; INC LR14 {{padding}} ;;{% endif %}
    {% for x in range(kw) %}
    {% set mask = (x-padding)%2 if in0_d3 <= 128 else 0 %}
    MULT.RC.VE LR13 LR15 {{mask}} {{'LR14' if in0_d3 <= 128 else 'LR0'}} {{full}} {{qi}} ; ACC.ADD {% if not loop.first %}; INC LR15 1 ; INC LR13 1 ; DEC LR14 1{% else %}; INC LR9 1 ; ADD LR8 LR8 {{cr.plane_rows}}{% endif %} ;;
    {% endfor %}
    BLT.S LR10 {{cr.channels}}.L ci_{{tag}} ;;
    {% endif %}
    B next_{{tag}} ;;
skip_{{tag}}:
    ADD LR9 LR9 {{cr.channels}}.H ;;
next_{{tag}}:
    INC LR7 1 ;;
    SUB LR10 LR7 LR5 ;;
    DEC LR10 {{kh}} ;;
    BLT.S LR10 CR0 ky_{{tag}} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR1 ; SET LR4 CR0 ; SET LR11 CR0 ;;
    DEC LR1 1 ;;
    INC LR11 128 ;;
    ADD LR12 LR11 LR11 ;;
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR12 ;;
{% if decimate %}LD.MASK LR0 {{cr.masks}} ;;{% endif %}
channel:
    SET LR5 CR0 ;;
    {{off('LR5', -padding)}}
line:
    SET LR6 CR0 ;;
tile:
{% if vector %}
    {{scan('a')}}
    INC LR6 1 ;;
{% if decimate %}
    ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{qo}} {{cr.scan_or_scalar}} LR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.scan_or_scalar}} LR11 ; INC LR6 1 ;;
    MULT.RC.VE LR11 CR1 7 LR0 {{full}} {{qo}} ; ACC.STRIDE 64 on off LR0 ;;
{% endif %}
{% else %}
    {# Displacements outside the cyclic window use the seed's scalar AGG. #}
    SET LR12 CR0 ;;
pixel:
    {{bias('AGG.SUM', 'LR12 ' ~ cr.scan_or_scalar ~ '.L')}}
    SET LR10 LR6 ;;
    {% for i in range(7) %}ADD LR10 LR10 LR10 ;;{% endfor %}
    ADD LR10 LR10 LR12 ;;
    {% if stride == 2 %}ADD LR10 LR10 LR10 ;;{% endif %}
    {{off('LR10', -padding)}}
scalar_ky:
    BLT.S LR7 CR0 scalar_skip_y ;;
    BGE.S LR7 {{cr.input_bounds}}.L scalar_skip_y ;;
    SET LR8 LR4 ; SET LR14 LR7 ;;
    {% for i in range(8) %}
    {% if ((in0_d3 + 127)//128 // 2**i) % 2 %}ADD LR8 LR8 LR14 ;;{% endif %}
    {% if (in0_d3 + 127)//128 >= 2**(i+1) %}ADD LR14 LR14 LR14 ;;{% endif %}
    {% endfor %}
    SET LR13 CR0 ;;
scalar_ci:
    LD.MULT.CYCLIC LR9 {{cr.weights}} LR0 ;;
    LD.MULT.CYCLIC LR9 {{cr.weights}} LR11 ; INC LR9 1 ;;
    INC LR9 1 ;;
    {% for x in range(kw) %}
    SET LR15 LR10 ; SET LR14 LR8 ;;
    {% if x %}INC LR15 {{x}} ;;{% endif %}
    BLT.S LR15 CR0 scalar_skip_x{{x}} ;;
    BGE.S LR15 {{cr.input_bounds}}.H scalar_skip_x{{x}} ;;
scalar_chunk{{x}}:
    BLT.S LR15 LR11 scalar_load{{x}} ;;
    INC LR14 1 ; DEC LR15 128 ; B scalar_chunk{{x}} ;;
scalar_load{{x}}:
    LD.MULT R0 LR14 {{cr.in0}} ;;
    SET LR14 CR0 ;;
    {% if x %}INC LR14 {{16*x}} ;;{% endif %}
    MULT.RC.VE LR14 LR15 0 LR0 {{full}} {{qi}} ; AGG.SUM LR12 {{cr.scan_or_scalar}}.L ;;
    MULT.RC.VE LR14 LR15 0 LR0 {{full}} {{qi}} ; AGG.SUM LR12 {{cr.scan_or_scalar}}.L ; INC LR14 128 ;;
scalar_skip_x{{x}}:
    NOP ;;
    {% endfor %}
    INC LR13 1 ; ADD LR8 LR8 {{cr.plane_rows}} ;;
    BLT.S LR13 {{cr.channels}}.L scalar_ci ;;
    B scalar_next_y ;;
scalar_skip_y:
    ADD LR9 LR9 {{cr.channels}}.H ;;
scalar_next_y:
    INC LR7 1 ;;
    SUB LR13 LR7 LR5 ;;
    DEC LR13 {{kh}} ;;
    BLT.S LR13 CR0 scalar_ky ;;
    INC LR10 {{stride}} ; INC LR12 1 ;;
    BGE.S LR10 {{cr.output_limits}}.H pixel_end ;;
    BLT.S LR12 LR11 pixel ;;
pixel_end:
    INC LR6 {{stride}} ;;
{% endif %}
    BGE.S LR6 {{cr.pitch}}.H last_tile ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{qo}} {{cr.out0}} LR1 ; INC LR1 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{act_out0}} {{tail}} {{qo}} {{cr.out0}} LR1 ; INC LR1 1 ; INC LR5 {{stride}} ;;
    BLT.S LR5 {{cr.output_limits}}.L line ;;
    ADD LR3 LR3 {{cr.channel_steps}}.L ; INC LR2 1 ;;
    BLT.S LR2 {{cr.channel_steps}}.H next_channel ;;
    SET LR10 CR0 ; SET LR2 CR0 ;;
next_group:
    ADD LR4 LR4 {{cr.plane_rows}} ; INC LR10 1 ;;
    BLT.S LR10 {{cr.channels}}.L next_group ;;
next_channel:
    {% set end = cout * out0_d2 * ((out0_d3 + 127)//128) - 1 %}
    SET LR10 CR0 ;;
    {% for j in range(2,-1,-1) %}
    {% if end >= 256**(j+1) %}
    {% for i in range(8) %}ADD LR10 LR10 LR10 ;;{% endfor %}
    {% endif %}
    {{off('LR10', (end // 256**j)%256)}}
    {% endfor %}
    BLT.S LR1 LR10 channel ;;
    HALT ;;

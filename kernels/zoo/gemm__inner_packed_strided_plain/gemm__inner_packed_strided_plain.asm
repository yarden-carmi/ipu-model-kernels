{% set chunks = (in0_d1 + 1) // 2 %}
{% set tiles = (in0_d2 + 127) // 128 %}
{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro dot(i, extra='') %}
    MULT.RC.VV LR{{8+i}} R0 0 LR8 {{full}} {{qi}} ; AGG.SUM LR12 {{full}}{{extra}} ;;
{% endmacro %}
{% macro next_group(branch='') %}
    INC LR5 4{{branch}} ;;
{% endmacro %}
{% macro position(count, more, extra='') %}
{% for i in range(count) %}
{% set step = 1 if not loop.last else (chunks - count + 1 if more else 0) %}
    {{dot(i, (' ; INC LR7 ' ~ step ~ ' ; LD.MULT R0 LR7 ' ~ cr.in0 if step else '') ~ (' ; INC LR12 1' if i == 0 else '') ~ (extra if loop.last else ''))}}
{% endfor %}
{% endmacro %}
{% macro group(tag, count, width, repeat, following) %}
{% set unroll = width <= 32 %}
{% if repeat %}
    SET LR15 {{cr.groups}} ;;
{% endif %}
{{tag}}_group:
{% for i in range(count) %}
    LD.MULT.CYCLIC LR4 {{cr.w}} LR{{8+i}} ; INC LR4 1 {% if loop.last %}; SET LR7 LR5 ; SUB LR12 LR8 CR1{% endif %} ;;
{% endfor %}
{% set limit = width - (3 if count == 1 else 2) %}
{% if not unroll %}
    SET LR1 CR0 ;;
{% endif %}
    LD.MULT R0 LR7 {{cr.in0}} {% if not unroll %}; INC LR1 {{limit}}{% endif %} ;;
{% if unroll %}
{% for pos in range(width - 1) %}
    {{position(count, true)}}
{% endfor %}
{% else %}
{{tag}}_pos:
    {{position(count, true, ' ; BLT.S LR12 LR1 ' ~ tag ~ '_pos')}}
{% endif %}
    {{position(count, false, ' ; DEC LR15 1 ; BNE LR15 CR1 ' ~ tag ~ '_advance' if repeat else '')}}
{% if repeat %}
    B {{tag}}_done ;;
{{tag}}_advance:
    {{next_group(' ; B ' ~ tag ~ '_group')}}
{{tag}}_done:
{% endif %}
{% if following %}
    {{next_group()}}
{% endif %}
{% endmacro %}
{% macro tile(tag, width, ds) %}
    LD.MULT R0 LR3 {{cr.in1}} ;;
    MULT.VE LR8 CR1 0 LR8 {{ds}} {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
    MULT.VE LR8 CR1 0 LR8 {{ds}} {{qi}} ; ACC.ADD ;;
{% if chunks >= 4 %}
    {{group(tag ~ '_full', 4, width, chunks >= 8, chunks % 4 != 0)}}
{% endif %}
{% if chunks % 4 %}
    {{group(tag ~ '_tail', chunks % 4, width, false, false)}}
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
{% endmacro %}
    SET LR3 CR0 ; SET LR13 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
    ADD LR10 LR9 LR9 ;;
    ADD LR11 LR10 LR9 ;;
batch:
    SET LR2 {{cr.s0_n}} ; SUB LR4 LR8 CR1 ;;
channel:
    SET LR14 LR13 ;;
{% if tiles > 1 %}
full_tile:
    SET LR5 LR14 ;;
    {# LR14 is the next tile base; use its distance from batch base to stop. #}
    {{tile('body', 128, full)}}
    {# Final R0 address is the last chunk of the last position. #}
    ADD LR14 LR7 CR1 ; SUB LR7 LR14 LR13 ; INC LR3 1 ;;
    BEQ LR7 LR0 full_done ;;
    DEC LR4 {{chunks + 1}} ; B full_tile ;;
full_done:
{% if in0_d2 % 128 %}
    DEC LR4 {{chunks + 1}} ;;
{% endif %}
{% endif %}
{% if in0_d2 % 128 or tiles == 1 %}
    SET LR5 LR14 ;;
    {{tile('tail', (in0_d2 - 1) % 128 + 1, cr.tail ~ '.L')}}
{% endif %}
    {% if in0_d2 % 128 or tiles == 1 %}INC LR3 1 ; {% endif %}DEC LR2 1 ; BNE LR2 CR1 channel ;;
    ADD LR13 LR13 {{cr.batch_stride}} ;;
    BLT.S LR13 {{cr.input_rows}} batch ;;
    HALT ;;

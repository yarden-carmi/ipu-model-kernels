{% set chunks = (k + 127) // 128 %}
{% set pack = [out0_d3, [1, 128 // out0_d2]|max]|min %}
{% macro row(count, height, tag, ds=cr.full ~ '.H') %}
    SET LR8 CR0 ; SET LR9 LR11 ; SET LR10 CR0 ;;
    INC LR10 {{ count }} ;;
{{ tag }}_x:
    SET LR12 LR9 ; SET LR13 CR0 ;;
    INC LR13 {{ height }} ;;
{{ tag }}_y:
{% if chunks == 1 %}
    SET LR4 LR6 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.full }}.L ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.full }}.L ;;
{% else %}
    SET LR2 LR12 ; SET LR4 LR6 ;;
    DEC LR4 1 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR1 CR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.full }}.L ; INC LR2 1 ;;
{% for z in range((chunks - 1 + 127) // 128) %}
    INC LR1 {{ [128, chunks - 1 - 128 * z]|min }} ;;
{% endfor %}
{{ tag }}_chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.full }}.L ; INC LR2 1 ; DEC LR1 1 ; BNE LR1 CR1 {{ tag }}_chunk ;;
{% endif %}
    INC LR8 1 ; ADD LR12 LR12 {{ cr.rowstep }} ; DEC LR13 1 ; BNE LR13 CR1 {{ tag }}_y ;;
{% for z in range((chunks + 127) // 128) %}
    INC LR9 {{ [128, chunks - 128 * z]|min }} ;;
{% endfor %}
    DEC LR10 1 ; BNE LR10 CR1 {{ tag }}_x ;;
    ADD LR4 LR6 {{ cr.weightstep }} ;;
    DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    SET LR14 CR0 ; DEC LR5 1 ;;
    INC LR14 {{ out0_d0 }} ;;
batch:
    SET LR6 CR0 ; SET LR15 {{ cr.n }} ;;
channel:
    SET LR11 LR7 ; SET LR3 {{ cr.groupcount }} ;;
group:
{% if out0_d2 <= 128 %}
    {{ row(pack, out0_d2, 'full') }}
{% else %}
{% for y in range((out0_d2 + 127) // 128) %}
    {{ row(1, [128, out0_d2 - 128 * y]|min, 'block' ~ y, cr.partial ~ '.H' if loop.last else cr.full ~ '.L') }}
{% if not loop.last %}
    SET LR1 {{ cr.rowstep }} ;;
{% for _ in range(7) %}    ADD LR1 LR1 LR1 ;;{% endfor %}
    ADD LR11 LR11 LR1 ;;
{% endif %}
{% endfor %}
    SUB LR11 LR11 {{ cr.blockback }} ;;
{% endif %}
    ADD LR11 LR11 {{ cr.groupstep }} ; DEC LR3 1 ; BNE LR3 CR1 group ;;
{% if out0_d3 % pack %}
    {{ row(out0_d3 % pack, out0_d2, 'partial', cr.partial ~ '.L') }}
{% endif %}
    ADD LR6 LR6 {{ cr.weightstep }} ; DEC LR15 1 ; BNE LR15 CR1 channel ;;
    ADD LR7 LR7 {{ cr.batchstep }} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;

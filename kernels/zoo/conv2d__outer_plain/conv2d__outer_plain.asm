{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro adjust(reg, n) %}
{% for i in range(0, n|abs, 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ [255, (n|abs)-i]|min }} ;;
{% endfor %}
{% endmacro %}

{% macro tap(ky, kx) %}
    SET LR10 LR11 ; SET LR14 LR12 ;;
    {{ adjust('LR10', ky - padding) }}
    {{ adjust('LR14', kx - padding) }}
    BLT.S LR10 CR0 skip_{{ky}}_{{kx}} ;;
    BGE.S LR10 {{ cr.input_hw }}.H skip_{{ky}}_{{kx}} ;;
    BLT.S LR14 CR0 skip_{{ky}}_{{kx}} ;;
    BGE.S LR14 {{ cr.input_hw }}.L skip_{{ky}}_{{kx}} ;;
    ADD LR10 LR9 LR8 ;;
    {{ adjust('LR10', ((ky-padding)*in0_d3 + kx-padding)*chunks) }}
{% for chunk in range(chunks) %}
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ qi }} ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR10 1 ; INC LR13 1 ;;
{% endfor %}
    B done_{{ky}}_{{kx}} ;;
skip_{{ky}}_{{kx}}:
    {{ adjust('LR13', chunks) }}
done_{{ky}}_{{kx}}:
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ;;
output_channel:
    SET LR5 CR0 ; SET LR8 CR0 ; SET LR12 CR0 ;;
output_row:
    SET LR6 CR0 ;;
output_x:
    SET LR4 CR0 ; SET LR9 CR0 ; SET LR11 CR0 ;;
output_y:
    LD.MULT.CYCLIC LR7 {{ cr.weights }} LR0 ; SET LR13 LR7 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ qi }} ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; INC LR13 1 ;;
{% for ky in range(kh) %}{% for kx in range(kw) %}{{ tap(ky, kx) }}{% endfor %}{% endfor %}
    INC LR4 1 ; INC LR6 1 ; INC LR11 {{ stride }} ;;
    {{ adjust('LR9', stride*in0_d3*chunks) }}
    BLT.S LR4 {{ cr.out_h }} output_y ;;
    INC LR5 1 ; INC LR12 {{ stride }} ;;
    {{ adjust('LR8', stride*chunks) }}
    BLT.S LR6 {{ cr.active }} output_x ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ qo }} {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    BLT.S LR5 {{ cr.out_w }} output_row ;;
    INC LR1 1 ;;
    {{ adjust('LR7', 1 + kh*kw*chunks) }}
    BLT.S LR1 {{ cr.out_c }} output_channel ;;
    HALT ;;

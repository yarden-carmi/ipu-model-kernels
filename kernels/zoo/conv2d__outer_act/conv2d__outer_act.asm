{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set ib = (cin + 127) // 128 %}
{% set dw = cin == groups and cin == cout %}
{% set blocks = 1 if dw else ib %}

{# Adapt the cyclic coefficient MAC to reduce input channels instead of
   broadcasting into output channels. Each dot lands in its spatial lane. #}
{% macro tap(x) %}
{% if padding %}
    BLT.S LR7 CR0 omit_x_{{x}} ; SET LR11 LR10 ;;
    BGE.S LR7 {{ cr.bounds }}.L omit_x_{{x}} ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
{% else %}
    SET LR11 LR10 ;;
{% endif %}
{% for b in range(blocks) %}
    LD.MULT.CYCLIC LR6 {{ cr.weights }} LR0 ; INC LR6 1 ;;
{% if not padding or b > 0 %}
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
{% endif %}
    {{ 'MULT.RC.VE LR0 LR15' if dw else 'MULT.RC.VV LR0 R0' }} 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR4 {{ one if dw else full }} ; LD.MULT.CYCLIC LR6 {{ cr.weights }} LR0 ; INC LR6 1 ;;
    {{ 'MULT.RC.VE LR0 LR15' if dw else 'MULT.RC.VV LR0 R0' }} 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR4 {{ one if dw else full }} {% if not loop.last %}; INC LR11 1{% endif %} ;;
{% endfor %}
{% if padding %}
    B next_x_{{x}} ;;
omit_x_{{x}}:
    INC LR6 {{ 2 * blocks }} ;;
next_x_{{x}}:
{% endif %}
{% if x < kw - 1 %}
    INC LR7 1 ; INC LR10 {{ ib }} ;;
{% endif %}
{% endmacro %}

{% macro clear() %}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    DEC LR1 1 ; SET LR13 CR0 ; SET LR15 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR3 CR0 ;;
{% if padding %}
    DEC LR2 {{ padding }} ;;
{% for _ in range(padding) %}
    SUB LR3 LR3 {{ cr.pitch }} ;;
{% endfor %}
    DEC LR3 {{ padding * ib }} ;;
{% endif %}
group:
    SET LR12 CR0 ; SET LR14 CR0 ; SET LR4 CR0 ;;
    {{ clear() }}
output_y:
    SET LR7 CR0 ; SET LR8 LR3 ;;
{% if padding %}
    DEC LR7 {{ padding }} ;;
{% endif %}
output_x:
    SET LR6 LR5 ; SET LR9 CR0 ;;
    DEC LR6 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.weights }} LR0 ; INC LR6 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR4 {{ one }} ; LD.MULT.CYCLIC LR6 {{ cr.weights }} LR0 ; INC LR6 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR4 {{ one }} ; SET LR10 LR8 ;;
{% if dw and ib > 1 %}
    SET LR11 LR13 ;;
{% for b in range(1, ib) %}
    BLT.S LR11 {{ cr.lanes }}.L dw_block_ready ;;
    DEC LR11 128 ; INC LR10 1 ;;
{% endfor %}
dw_block_ready:
{% endif %}
tap_y:
{% if padding %}
    BLT.S LR2 CR0 omit_y ;;
    BGE.S LR2 {{ cr.bounds }}.H omit_y ;;
{% endif %}
{% for x in range(kw) %}
    {{ tap(x) }}
{% endfor %}
{% if kw > 1 %}
    DEC LR7 {{ kw - 1 }} ; DEC LR10 {{ (kw - 1) * ib }} ;;
{% endif %}
{% if padding %}
    B next_y ;;
omit_y:
    INC LR6 {{ 2 * kw * blocks }} ;;
next_y:
{% endif %}
    INC LR2 1 ; INC LR9 1 ; ADD LR10 LR10 {{ cr.pitch }} ; BLT.S LR9 {{ cr.trips }}.L tap_y ;;
    DEC LR2 {{ kh }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.lanes }}.L after_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR14 1 ; SET LR4 CR0 ;;
    {{ clear() }}
after_store:
    INC LR7 {{ stride }} ; INC LR8 {{ stride * ib }} ; BLT.S LR7 {{ cr.last }}.L output_x ;;
    BEQ LR2 {{ cr.last }}.H finish_group ;;
    BEQ LR12 {{ cr.trips }}.H finish_group ;;
{% for _ in range(stride) %}
    ADD LR3 LR3 {{ cr.pitch }} ;;
{% endfor %}
    INC LR2 {{ stride }} ; INC LR12 1 ; B output_y ;;
finish_group:
    BEQ LR4 CR0 pad_group ;;
    BEQ LR2 {{ cr.last }}.H last_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR14 1 ; B pad_group ;;
last_tail:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tails }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR14 1 ;;
pad_group:
    BEQ LR14 {{ cr.plane }}.L group_done ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.lanes }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR14 1 ; B pad_group ;;
group_done:
    BEQ LR2 {{ cr.last }}.H channel_done ;;
{% for _ in range(stride) %}
    ADD LR3 LR3 {{ cr.pitch }} ;;
{% endfor %}
    INC LR2 {{ stride }} ; B group ;;
channel_done:
    BGE.S LR13 {{ cr.plane }}.H done ;;
    INC LR13 1 ; ADD LR5 LR5 {{ cr.coeff_step }} ;;
{% if dw %}
    INC.MODP2 LR15 CR1 7 ;;
{% endif %}
    B channel ;;
done:
    HALT ;;

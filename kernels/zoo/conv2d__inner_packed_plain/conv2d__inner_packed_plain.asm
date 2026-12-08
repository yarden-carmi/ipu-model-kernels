{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act_out0 = act_out0 | default('identity') %}
{% set ds = cr.full ~ '.L' %}
{% set ip = 2 if in0_d3 == 64 else 1 %}
{% set op = 2 if out0_d3 == 64 else 1 %}
{% set groups_y = (out0_d2 + op - 1) // op %}
{% set ix = (in0_d3 * ip + 127) // 128 %}
{% set ox = (out0_d3 * op + 127) // 128 %}
{% set fast = stride == 1 and in0_d2 == out0_d2 and in0_d3 == out0_d3 and in0_d3 <= 128 %}
{% set regular = in0_d3 in [16,32,64,128] %}
{% macro step(r,n) %}
{% for k in range(0,n|abs,255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro bias_row() %}
    SET LR3 LR2 ;;
    LD.MULT.CYCLIC LR3 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR15 ; INC LR3 1 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR3 1 ;;
{% endmacro %}
{% macro stream(ky, tag, a, b) %}
{% set dy = ky - padding %}
{% set shift = (dy % ip) * in0_d3 %}
    SET LR5 LR4 ; SET LR13 CR0 ;;
    {{ step('LR5', dy // ip) }}
{% if shift %}
    SET LR6 LR5 ;; INC LR6 1 ;;
{% endif %}
    SUB LR5 LR5 {{ cr.iy }} ; SUB LR6 LR6 {{ cr.iy }} ; DEC LR3 1 ;;
{% if not a %}    LD.MULT.CYCLIC LR15 {{ cr.weights }} LR9 ;;{% endif %}
{% if shift and not b %}    LD.MULT.CYCLIC LR15 {{ cr.weights }} LR10 ;;{% endif %}
block_{{tag}}:
    LD.MULT R0 LR3 {{ cr.weights }} ; INC LR3 1 ; SET LR8 CR0 ; SET LR7 CR0 ;;
    LD.MULT R1 LR3 {{ cr.weights }} ; INC LR3 1 ; INC LR7 {{ 32 * kw - 1 }} ; INC LR8 127 ;;
{% if in0_d1 % 32 %}
    SET LR14 {{ cr.chan }}.L ;; DEC LR14 {{ in0_d1 % 32 }} ;;
    BLT.S LR13 LR14 block_full_{{tag}} ;;
    DEC LR7 {{ (32 - in0_d1 % 32) * kw }} ;;
block_full_{{tag}}:
{% endif %}
    SET LR14 LR9 ; SET LR12 {{ 'CR1' if padding else 'CR0' }} ;;
    {{ step('LR14', shift - padding) }}
    SET LR11 LR14 ;;
ic_{{tag}}:
{% if a %}    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR9 ; ADD LR5 LR5 {{ cr.iy }} ;;{% endif %}
{% if shift and b %}    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR10 ; ADD LR6 LR6 {{ cr.iy }} ;;{% endif %}
{% for kx in range(kw) %}
    MULT.RC.VE LR11 LR8 0 LR12 {{ cr.tailds }}.H {{ qi }} ; ACC.ADD ; DEC LR8 127 {% if kx %}; INC LR11 1 ; DEC LR12 1{% else %}; INC LR13 1{% endif %} ;;
    MULT.RC.VE LR11 LR8 0 LR12 {{ cr.tailds }}.H {{ qi }} ; ACC.ADD ; INC LR8 128 {% if loop.last %}; BLT.S LR8 LR7 reset_{{tag}} {% endif %} ;;
{% endfor %}
    BLT.S LR13 {{ cr.chan }}.L block_{{tag}} ;;
    INC LR3 1 ; B stream_end_{{tag}} ;;
reset_{{tag}}:
    SET LR11 LR14 ; SET LR12 {{ 'CR1' if padding else 'CR0' }} ; B ic_{{tag}} ;;
stream_end_{{tag}}:
    SET LR15 CR0 ;;
{% endmacro %}
{% macro masked_tap(ky,kx) %}
{% set tag = ky ~ '_' ~ kx %}
    SET LR5 LR4 ; SET LR11 LR9 ; SET LR13 CR0 ;;
    {{ step('LR5',ky-padding) }}
    {{ step('LR11',kx-padding) }}
    BLT.S LR5 CR0 masked_skip_{{tag}} ;;
    BGE.S LR5 {{ cr.geometry }}.L masked_skip_{{tag}} ;;
    SUB LR5 LR5 {{ cr.iy }} ; DEC LR3 1 ;;
    SET LR7 {{ cr.chan }}.L ;; DEC LR7 1 ;;
masked_{{tag}}:
    LD.MULT R0 LR3 {{ cr.weights }} ; INC LR3 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR9 ; ADD LR5 LR5 {{ cr.iy }} ;;
    MULT.RC.VV LR11 R0 0 LR15 {{ ds }} {{ qi }} ; ACC.ADD ; LD.MULT R1 LR3 {{ cr.weights }} ; INC LR3 1 ;;
    MULT.RC.VV LR11 R1 0 LR15 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR13 1 ; BLT.S LR13 LR7 masked_{{tag}} ;;
    INC LR3 1 ; B masked_end_{{tag}} ;;
masked_skip_{{tag}}:
    ADD LR3 LR3 {{ cr.chan }}.L ;; ADD LR3 LR3 {{ cr.chan }}.L ;;
masked_end_{{tag}}:
{% endmacro %}
{% macro vector_tap(ky) %}
{% set dy = ky - padding %}
{% set g = dy // ip %}
{% set shift = dy % ip %}
{% if g < 0 %}
    BEQ LR4 CR0 first_{{ky}} ;;
{% endif %}
{% if g + shift > 0 %}
    SET LR14 {{ cr.geometry }}.L ;; DEC LR14 {{g + shift}} ;;
    BGE.S LR4 LR14 last_{{ky}} ;;
{% endif %}
    {{ stream(ky, ky ~ '_main', true, true) }}
{% if g != 0 or shift %}    B end_{{ky}} ;;{% endif %}
{% if g < 0 %}
first_{{ky}}:
{% if shift %}    {{ stream(ky, ky ~ '_first', false, true) }}
{% else %}    ADD LR3 LR3 {{ cr.chan }}.H ;;{% endif %}
    B end_{{ky}} ;;
{% endif %}
{% if g + shift > 0 %}
last_{{ky}}:
{% if shift and g == 0 and out0_d2 % 2 == 0 %}    {{ stream(ky, ky ~ '_last', true, false) }}
{% else %}    ADD LR3 LR3 {{ cr.chan }}.H ;;{% endif %}
{% endif %}
end_{{ky}}:
    SET LR15 CR0 ;;
{% endmacro %}
{% macro scalar_tap(ky,kx) %}
{% set tag = ky ~ '_' ~ kx %}
    SET LR9 LR7 ; SET LR10 LR6 ; SET LR8 CR0 ;;
    {{ step('LR9', kx-padding) }}
    {{ step('LR10', ky-padding) }}
    BLT.S LR9 CR0 skip_{{tag}} ;;
    BLT.S LR10 CR0 skip_{{tag}} ;;
    BGE.S LR9 {{ cr.bounds }}.L skip_{{tag}} ;;
    BGE.S LR10 {{ cr.geometry }}.H skip_{{tag}} ;;
{% if ip == 2 %}
y_{{tag}}:
    BLT.S LR10 LR14 y_done_{{tag}} ;;
    DEC LR10 2 ; INC LR8 1 ; B y_{{tag}} ;;
y_done_{{tag}}:
    BEQ LR10 CR0 x_done_{{tag}} ;;
    INC LR9 64 ;;
{% else %}
{% for i in range(ix) %}    ADD LR8 LR8 LR10 ;;{% endfor %}
{% for i in range(ix-1) %}
    BLT.S LR9 LR14 x_done_{{tag}} ;;
    DEC LR9 128 ; INC LR8 1 ;;
{% endfor %}
{% endif %}
x_done_{{tag}}:
    SET LR11 CR0 ; SUB LR8 LR8 {{ cr.iy }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.weights }} LR15 ;;
scalar_{{tag}}:
    LD.MULT R0 LR8 {{ cr.in0 }} ; ADD LR8 LR8 {{ cr.iy }} ;;
    MULT.RC.VE LR15 LR9 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR12 {{ cr.full }}.H ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR15 ; INC LR3 1 ;;
    MULT.RC.VE LR15 LR9 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR12 {{ cr.full }}.H ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR15 ; INC LR3 1 ; INC LR11 1 ; BLT.S LR11 LR13 scalar_{{tag}} ;;
    B next_{{tag}} ;;
skip_{{tag}}:
    ADD LR3 LR3 {{ cr.chan }}.L ;; ADD LR3 LR3 {{ cr.chan }}.L ;;
next_{{tag}}:
    SET LR15 CR0 ;;
{% endmacro %}
    SET LR15 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR2 CR1 ; DEC LR0 1 ;;
{% if fast %}
    SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR9 128 ; INC LR10 128 ;; INC LR10 128 ;;
channel:
    SET LR4 CR0 ;;
row:
    {{ bias_row() }}
{% if regular %}
{% for ky in range(kh) %}    {{ vector_tap(ky) }}{% endfor %}
{% else %}
{% for ky in range(kh) %}{% for kx in range(kw) %}{{ masked_tap(ky,kx) }}{% endfor %}{% endfor %}
{% endif %}
    INC LR4 1 ;;
    BGE.S LR4 {{ cr.geometry }}.L tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.outds }}.L {{ qo }} {{ cr.out0 }} LR0 ; INC LR0 1 ; B row ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tailds }}.L {{ qo }} {{ cr.out0 }} LR0 ; INC LR0 1 ;;
{% else %}
    SET LR13 {{ cr.chan }}.L ; SET LR14 CR0 ;; DEC LR13 1 ;;
    INC LR14 {{ 2 if ip == 2 else 128 }} ;;
channel:
    SET LR4 CR0 ; SET LR6 CR0 ;;
row:
    SET LR5 CR0 ; SET LR7 CR0 ; SET LR12 CR0 ;;
tile:
    {{ bias_row() }}
pixel:
    SET LR3 LR2 ;; INC LR3 2 ;;
{% for ky in range(kh) %}{% for kx in range(kw) %}    {{ scalar_tap(ky,kx) }}{% endfor %}{% endfor %}
    INC LR5 1 ; INC LR7 {{ stride }} ; INC LR12 1 ;;
    BGE.S LR5 {{ cr.bounds }}.H end_x ;;
{% if ox > 1 %}
    BLT.S LR12 LR14 pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.outds }}.L {{ qo }} {{ cr.out0 }} LR0 ; INC LR0 1 ; SET LR12 CR0 ; B tile ;;
{% else %}
    B pixel ;;
{% endif %}
end_x:
    INC LR4 1 ; INC LR6 {{ stride }} ;;
{% if op == 2 %}
    BGE.S LR4 {{ cr.size }}.H tail ;;
    SET LR10 CR0 ;; INC LR10 128 ;;
    BGE.S LR12 LR10 full_row ;;
    SET LR5 CR0 ; SET LR7 CR0 ; B pixel ;;
full_row:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.outds }}.H {{ qo }} {{ cr.out0 }} LR0 ; INC LR0 1 ;;
    BLT.S LR4 {{ cr.size }}.H row ;;
{% if op == 2 %}    B channel_end ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tailds }}.L {{ qo }} {{ cr.out0 }} LR0 ; INC LR0 1 ;;
channel_end:
{% endif %}
{% endif %}
    ADD LR2 LR2 {{ cr.wstride }} ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.size }}.L channel ;;
    HALT ;;

{% set pack = 2 if 32 < out0_d3 <= 64 else 1 %}
{% set chunks = (in0_d1 + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set y_end = out0_d2 * stride - padding %}

{# Pool all channel lanes before transposing. Only one output row group is buffered. #}
{% macro pool_row(tag) %}
    SET LR7 CR0 ; SET LR6 LR5 ; SET LR14 CR0 ;;
{% if not padding %}
    INC LR7 {{ stride }} ; INC LR14 {{ out0_d3 * stride }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {% if chunks > 1 %}SET LR12 CR0 ;; INC LR12 {{ chunks }} ;;{% endif %}
{% else %}
    DEC LR7 {{ padding }} ;;
{% endif %}
pixel_{{ tag }}:
{% if padding %}
    SET LR12 CR0 ;;
{% endif %}
{% for ky in range(k) %}{% for kx in range(k) %}
    {% set tap = tag ~ '_' ~ ky ~ '_' ~ kx %}
    {% if padding %}
    SET LR14 LR15 ;; {% if ky %}INC LR14 {{ ky }} ;;{% endif %}
    BLT.S LR14 CR0 skip_{{ tap }} ;;
    SET LR6 CR0 ;; INC LR6 {{ in0_d2 }} ;; BGE.S LR14 LR6 skip_{{ tap }} ;;
    SET LR14 LR7 ;; {% if kx %}INC LR14 {{ kx }} ;;{% endif %}
    BLT.S LR14 CR0 skip_{{ tap }} ;;
    SET LR6 CR0 ;; INC LR6 {{ in0_d3 }} ;; BGE.S LR14 LR6 skip_{{ tap }} ;;
    SET LR6 LR5 ;;
    {% for j in range(ky) %}ADD LR6 LR6 {{ cr.row_step }} ;;{% endfor %}
    {% if kx %}INC LR6 {{ kx * chunks }} ;{% endif %} LD.MULT R0 LR6 {{ cr.in0 }} ;;
    BNE LR12 CR0 more_{{ tap }} ;;
    MULT.VE LR8 CR1 0 LR8 {{ cr.full }}.L {{ q }} ; ACC.MAX.FIRST ; INC LR12 1 ; B skip_{{ tap }} ;;
more_{{ tap }}:
    MULT.VE LR8 CR1 0 LR8 {{ cr.full }}.L {{ q }} ; ACC.MAX ;;
skip_{{ tap }}:
    {% else %}
    MULT.VE LR8 CR1 0 LR8 {{ cr.full }}.L {{ q }} ; ACC.MAX{% if ky == 0 and kx == 0 %}.FIRST{% endif %}
    {% if ky == 0 and kx == 0 %} ; ADD LR6 LR5 {{ 'CR1' if chunks == 1 else 'LR12' }} ; LD.MULT R0 LR6 {{ cr.in0 }}
    {% elif kx + 1 < k %} ; INC LR6 {{ chunks }} ; LD.MULT R0 LR6 {{ cr.in0 }}
    {% elif ky + 1 < k %} ; ADD LR6 LR6 {{ cr.tap_wrap }} ; LD.MULT R0 LR6 {{ cr.in0 }}
    {% else %}
    ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ q }} {{ cr.pooled }} LR11
    ; INC LR11 1 ; INC LR5 {{ stride * chunks }} ; INC LR7 {{ stride }}
    ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR7 LR14 pixel_{{ tag }}
    {% endif %} ;;
    {% endif %}
{% endfor %}{% endfor %}
{% if padding %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ q }} {{ cr.pooled }} LR11 ; INC LR11 1 ; INC LR5 {{ stride * chunks }} ; INC LR7 {{ stride }} ;;
    SET LR14 CR0 ;; INC LR14 {{ out0_d3 * stride - padding }} ;; BLT.S LR7 LR14 pixel_{{ tag }} ;;
{% endif %}
{% endmacro %}

{% macro gather(n, tag, ds) %}
    SET LR11 CR0 ; SET LR14 CR0 ;; DEC LR11 1 ; {% if n >= 2 %}INC LR14 {{ n - 2 }}{% else %}DEC LR14 1{% endif %} ; LD.MULT R0 LR12 {{ cr.pooled }} ;;
gather_{{ tag }}:
    MULT.EE LR4 CR1 0 LR8 {{ cr.full }}.L {{ q }} ; AGG.SUM.FIRST LR11 {{ cr.gather_ds }}.L ; INC LR11 1 ; INC LR12 1 ; LD.MULT R0 LR12 {{ cr.pooled }} ; BLT.S LR11 LR14 gather_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR13 ; INC LR13 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ;;
{% if padding %}
    SUB LR0 LR0 {{ cr.row_step }} ; DEC LR0 {{ chunks }} ;;
{% endif %}
batch:
    SET LR2 CR0 ;; {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
group:
    SET LR3 LR0 ; SET LR9 CR0 ; SET LR13 LR1 ;; DEC LR13 1 ;;
chunk:
    SET LR5 LR3 ; SET LR15 LR2 ; SET LR11 CR0 ;; DEC LR11 1 ;;
    {{ pool_row('first') }}
{% if pack == 2 %}
    INC LR15 {{ stride }} ;;
    {% if out0_d2 % 2 %}
    SET LR14 CR0 ;; INC LR14 {{ y_end }} ;; BGE.S LR15 LR14 end_second ;;
    {% endif %}
    ADD LR5 LR3 {{ cr.row_step }} ;;
    {% if stride == 2 %}ADD LR5 LR5 {{ cr.row_step }} ;;{% endif %}
    {{ pool_row('second') }}
{% endif %}
{% if pack == 2 and out0_d2 % 2 %}end_second:{% endif %}
    SET LR4 CR0 ;;
channel:
    SET LR12 CR0 ;;
{% if pack == 2 and out0_d2 % 2 %}
    SET LR14 CR0 ;; INC LR14 {{ y_end }} ;; BLT.S LR15 LR14 pair ;;
    {{ gather(out0_d3, 'odd', cr.odd_ds ~ '.L') }}
    B channel_done ;;
pair:
{% endif %}
{% set width = pack * out0_d3 %}
{% for start in range(0, width, 128) %}
    {% set n = [128, width - start] | min %}
    {{ gather(n, start, cr.full ~ '.L' if n == 128 else cr.gather_ds ~ '.H') }}
{% endfor %}
channel_done:
    ADD LR13 LR13 {{ cr.plane_step }} ; INC LR4 1 ; INC LR9 1 ;;
    DEC LR13 {{ (width + 127) // 128 }} ; SET LR14 CR0 ;;
    INC LR14 {{ out0_d1 }} ;; BGE.S LR9 LR14 group_done ;;
    SET LR14 CR0 ;; INC LR14 128 ;; BLT.S LR4 LR14 channel ;;
    INC LR3 1 ; B chunk ;;
group_done:
    ADD LR0 LR0 {{ cr.group_step }} ; INC LR1 {{ (width + 127) // 128 }} ; INC LR2 {{ pack * stride }} ;;
    SET LR14 CR0 ;; INC LR14 {{ y_end }} ;; BLT.S LR2 LR14 group ;;
    ADD LR0 LR0 {{ cr.input_fix }} ; ADD LR1 LR1 {{ cr.output_fix }} ; INC LR10 1 ;;
    SET LR14 CR0 ;; INC LR14 {{ in0_d0 }} ;; BLT.S LR10 LR14 batch ;;
    HALT ;;

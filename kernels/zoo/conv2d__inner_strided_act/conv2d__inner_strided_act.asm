{% set ic = (in0_d3 + 127) // 128 %}
{% set oc = (out0_d3 + 127) // 128 %}
{% set scalar = stride != 1 or kw - padding > 4 %}
{% set digits = 2 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds_pair ~ '.L' %}
{% set one = cr.ds_pair ~ '.H' %}

{% if cin == 1 and groups == 1 and kh == 3 and kw == 3 and stride == 1 and padding == 0 and ic == 2 and oc == 2 and out0_d2 + 2 == in0_d2 and out0_d3 + 2 == in0_d3 %}
{# Two-chunk, pre-padded stencil. Keep both chunks in adjacent cyclic
   slots when a shift crosses their boundary. Pipeline the next weight or
   source row on each multiply; the layout and split digits are unchanged. #}
{% macro tile_chunk(chunk) %}
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ; ADD LR9 LR2 {{ 'CR1' if chunk else 'CR0' }} {% if chunk == 0 %}; SET LR13 LR2{% endif %} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    {% for y in range(3) %}
    {% if chunk == 0 %}LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR12 ; INC LR13 {{ 1 if y == 0 else 2 }} ;;{% endif %}
    LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ;;
    {% for tap in range(6) %}
    MULT.RC.VE {{ ['LR0', 'LR6', 'LR10'][tap // 2] }} LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD
    {%- if tap < 5 %} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }}
    {%- elif y < 2 %} ; INC LR9 2 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0
    {%- else %} ; SET LR7 LR4 ; LD.MULT R0 LR7 {{ cr.weights }} ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ full if chunk == 0 else cr.tail ~ '.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
        {%- if chunk == 1 %} ; INC LR2 2 ; BLT.S LR2 LR8 tile_row{% endif %}
    {%- endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    DEC LR1 1 ; SET LR6 CR1 ; SET LR12 {{ cr.slot }}.L ;;
    SET LR10 CR0 ; SET LR8 {{ cr.heights }}.H ;;
    INC LR10 2 ; ADD LR8 LR8 LR8 ;;
    DEC LR8 2 ;;
tile_channel:
    SET LR2 CR0 ; SET LR7 LR4 ;;
    LD.MULT R0 LR7 {{ cr.weights }} ;;
tile_row:
    {{ tile_chunk(0) }}
    {{ tile_chunk(1) }}
    ADD LR4 LR4 {{ cr.ciend }} ;;
    BLT.S LR4 {{ cr.wend }} tile_channel ;;
    HALT ;;
{% else %}

{# The starter's split coefficients now feed spatial lanes. LR9 is the
   source row, LR8 its signed y coordinate, and LR7 the coefficient row. #}
{% macro vector_taps(chunk) %}
    {% set lanes = cr.tail ~ '.L' if chunk == oc - 1 else full %}
    {% set left = chunk > 0 and chunk <= ic and padding > 0 %}
    {% set right = chunk + 1 < ic and kw - 1 > padding %}
    {% if chunk < ic %}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 {% if left %}; SUB LR13 LR9 CR1{% elif right %}; ADD LR13 LR9 CR1{% endif %} ; SET LR11 LR12 ; SET LR10 CR0 ;;
    {% else %}
    SET LR13 {{ cr.wend }} ; SET LR11 LR12 ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR13 {{ cr.weights }} LR12 {% if left %}; SUB LR13 LR9 CR1{% endif %} ;;
    {% endif %}
    {% if left %}LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 {% if right %}; ADD LR13 LR9 CR1{% endif %} ;;{% endif %}
    {% if right %}LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR14 ;;{% endif %}
    {% if padding %}DEC LR11 {{ padding }} {% if not left %}; INC LR10 {{ padding }}{% endif %} ;;{% endif %}
    {% for x in range(kw) %}
    {% set next = x + 1 - padding %}
    {% set last_x = loop.last %}
    {% if loop.first %}LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ;;{% endif %}
    {% for d in range(digits) %}
    MULT.RC.VE LR11 LR0 0 LR10 {{ lanes }} {{ q }} ; ACC.ADD {% if not loop.last or not last_x %}; LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1{% endif %} {% if loop.last and not last_x %}; INC LR11 1 {% if (next <= 0 and not left) or (next > 0 and not right) %}; DEC LR10 1{% endif %}{% endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}

{# Wide shifts and stride two use in-place scalar gathers. Split the
   destination interval at source-row boundaries; no intermediate stores. #}
{% macro scalar_taps(chunk) %}
    {% set n = [128, out0_d3 - 128 * chunk] | min %}
    {% for x in range(kw) %}
    {% set start = 128 * chunk * stride + x - padding %}
    LD.MULT.CYCLIC LR7 {{ cr.weights }} LR0 ; INC LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.weights }} LR12 ; INC LR7 1 ;;
    {% for src in range([0, start // 128] | max, [ic, (start + (n - 1) * stride) // 128 + 1] | min) %}
    {% set lo = [0, (128 * src - start + stride - 1) // stride] | max %}
    {% set hi = [n, (([128 * (src + 1), in0_d3] | min) - start + stride - 1) // stride] | min %}
    {% if hi > lo %}
    SET LR13 LR9 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    {% if src %}INC LR13 {{ src }} ;;{% endif %}
    LD.MULT R0 LR13 {{ cr.in0 }} ; INC LR10 {{ start + lo * stride - 128 * src }} ; {{ 'INC LR11 ' ~ (lo - 1) if lo else 'DEC LR11 1' }} ; SET LR6 CR0 ;;
    INC LR6 {{ hi - 1 }} ;;
pixels_{{ chunk }}_{{ x }}_{{ src }}:
    MULT.RC.VE LR0 LR10 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR11 {{ one }} ; INC LR11 1 ;;
    MULT.RC.VE LR12 LR10 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR11 {{ one }} ; INC LR10 {{ stride }} ; BLT.S LR11 LR6 pixels_{{ chunk }}_{{ x }}_{{ src }} ;;
    {% endif %}
    {% endfor %}
    {% endfor %}
{% endmacro %}

{% macro tap_row(chunk, tag, guard) %}
    {% if guard %}
    {% if padding %}BLT.S LR8 CR0 skip_{{ chunk }}_{{ tag }} ;;{% endif %}
    BGE.S LR8 {{ cr.heights }}.L skip_{{ chunk }}_{{ tag }} ;;
    {% endif %}
    {% if scalar %}{{ scalar_taps(chunk) }}{% else %}{{ vector_taps(chunk) }}{% endif %}
    {% if guard %}
    B next_{{ chunk }}_{{ tag }} ;;
skip_{{ chunk }}_{{ tag }}:
    INC LR7 {{ digits * kw }} ;;
next_{{ chunk }}_{{ tag }}:
    {% endif %}
{% endmacro %}

{% macro block(chunk) %}
    SET LR7 LR4 ; ADD LR5 LR4 {{ cr.ciend }} ; ADD LR9 LR3 LR2 ;;
    {% for i in range(ic - 1) %}ADD LR9 LR9 LR2 ;;{% endfor %}
    {% if chunk and not scalar %}INC LR9 {{ chunk }} ;;{% endif %}
    SET LR8 LR2 {% if scalar %}; ADD LR13 LR7 CR1{% endif %} ;;
    {% if scalar %}LD.MULT R0 LR7 {{ cr.weights }} ;;
    LD.MULT R1 LR13 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.EE LR12 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR7 1 ;;
    {% else %}
    DEC LR7 1 ;;
    LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ;;
    {% for d in range(digits) %}
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} {% if not loop.last %}; LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1{% endif %} ;;
    {% endfor %}
    {% endif %}
    {% if not scalar and padding == 0 and kh <= 3 %}
ci_{{ chunk }}:
    {% for y in range(kh) %}
    {{ tap_row(chunk, y, false) }}
    {% if not loop.last %}INC LR9 {{ ic }} ;;{% endif %}
    {% endfor %}
    {% else %}
ky_{{ chunk }}:
    {{ tap_row(chunk, 'loop', true) }}
    ADD LR13 LR2 {{ cr.slot }}.H ; INC LR8 1 ; INC LR9 {{ ic }} ;;
    BLT.S LR8 LR13 ky_{{ chunk }} ;;
    {% endif %}
    {% if cin > groups %}
    ADD LR13 LR7 CR1 ;;
    BGE.S LR13 LR5 store_{{ chunk }} ;;
    INC LR7 {{ digits }} ;;
    ADD LR9 LR9 {{ cr.plane }} ; SET LR8 LR2 ;;
    {% set rewind = ic * (kh - 1 if padding == 0 and kh <= 3 and not scalar else kh) %}
    {% if rewind %}DEC LR9 {{ rewind }} ;;{% endif %}
    B {{ 'ci_' if not scalar and padding == 0 and kh <= 3 else 'ky_' }}{{ chunk }} ;;
    {% endif %}
store_{{ chunk }}:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if chunk == oc - 1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR12 {{ cr.slot }}.L ; SET LR15 {{ cr.groupend }} ;;
    ADD LR14 LR12 LR12 ; DEC LR1 1 ;;
channel:
    SET LR2 CR0 ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
row:
    {% for chunk in range(oc) %}{{ block(chunk) }}{% endfor %}
    INC LR2 {{ stride }} ;;
    BLT.S LR2 {{ cr.heights }}.H row ;;
    SET LR4 LR5 ;;
    BGE.S LR4 {{ cr.wend }} finish ;;
    BLT.S LR4 LR15 channel ;;
    ADD LR3 LR3 {{ cr.groupstep }} ; ADD LR15 LR15 {{ cr.groupend }} ; B channel ;;
finish:
    HALT ;;
{% endif %}

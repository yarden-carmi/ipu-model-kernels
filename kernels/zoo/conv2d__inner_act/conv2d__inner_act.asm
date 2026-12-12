{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.sizes ~ '.L' %}
{% set tail = cr.sizes ~ '.H' %}
{% set digits = 3 if stride == 2 and cin > groups else 2 %}
{% set pack = 2 if out0_d2 % 2 == 0 and 32 < out0_d3 <= 64 else 1 %}
{% set vector = in0_d3 <= 128 and (out0_d3 - 1) * stride < 128 and padding <= 3 and kw - 1 - padding <= 3 %}
{% set compact_dw = vector and cin == groups == cout and kh * kw <= 32 %}
{% set mask = 0 if stride == 2 else 1 %}
{% set pitch = (in0_d3 + 127) // 128 %}
{% macro shift(r, n) %}
{% if n %}{{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ n|abs }} ;;{% endif %}
{% endmacro %}
{% macro bias(acc, dest, ds) %}
    SET LR10 LR3 ; LD.MULT R0 LR10 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 {{ mask }} LR0 {{ full }} {{ qi }} ; {{ acc }}.FIRST {{ dest }} {{ ds }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 {{ mask }} LR0 {{ full }} {{ qi }} ; {{ acc }} {{ dest }} {{ ds }} ; INC LR10 1 ;;
{% endmacro %}
{# Scalar edge path for wide rows or tap displacements outside the cyclic
   window's hardware range. Keep the seed's per-pixel AGG accumulation. #}
{% macro pixel_tap(x) %}
    BLT.S LR11 CR0 skip_x{{ x }} ;;
    BGE.S LR11 {{ cr.lane_config }}.L skip_x{{ x }} ;;
    SET LR12 LR11 ;;
{% if pitch == 2 %}
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    BLT.S LR11 LR14 left_x{{ x }} ;;
    ADD LR14 LR9 CR1 ; DEC LR12 128 ; LD.MULT R0 LR14 {{ cr.in0 }} ; B loaded_x{{ x }} ;;
left_x{{ x }}:
{% endif %}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
{% if pitch == 2 %}loaded_x{{ x }}:{% endif %}
    SET LR14 CR0 ;;
{% for d in range(digits) %}
    MULT.RC.VE LR14 LR12 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR15 {{ cr.mask_config }}.L {% if d %}; INC LR14 128{% elif x %}; INC LR14 {{ 16*x }}{% endif %} ;;
{% endfor %}
skip_x{{ x }}:
{% if x + 1 < kw %}INC LR11 1 ;;{% else %}NOP ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR6 {{ cr.group_rows }} ;;
    DEC LR1 1 ;;
{% if stride == 2 and vector %}
    LD.MASK LR0 {{ cr.mask_config }} ;;
{% endif %}
channel:
    SET LR5 CR0 ; SET LR15 CR0 ;;
    {{ shift('LR5', -padding) }}
{% if compact_dw %}
    LD.MULT R0 LR3 {{ cr.weights }} ; ADD LR10 LR3 CR1 ; SET LR8 CR0 ;;
    LD.MULT R1 LR10 {{ cr.weights }} ; INC LR8 128 ;;
{% endif %}
scanline:
{% if vector %}
{% if compact_dw %}
    MULT.EE LR0 CR1 {{ mask }} LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ADD LR9 LR4 LR5 ; SET LR7 LR5 ;;
    MULT.EE LR8 CR1 {{ mask }} LR0 {{ full }} {{ qi }} ; ACC.ADD ; SET LR12 CR0 ;;
{% for y in range(kh) %}
    {% if y < padding %}BLT.S LR7 CR0 dw_skip_{{ y }} ;;{% endif %}
    {% if (out0_d2-1)*stride-padding+y >= in0_d2 %}BGE.S LR7 {{ cr.limits }}.L dw_skip_{{ y }} ;;{% endif %}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    SET LR12 CR0 ;;
{% for x in range(kw) %}
    {% set tapmask = (x-padding)%2 if stride == 2 else 1 %}
    MULT.RC.VE LR11 LR12 {{ tapmask }} LR13 {{ full }} {{ qi }} ; ACC.ADD ; {% if loop.first %} INC LR12 {{ 1+y*kw }} {% else %} DEC LR12 127 {% endif %}{% if loop.first and padding %}; DEC LR11 {{ padding }} ; INC LR13 {{ padding }}{% elif not loop.first %}; INC LR11 1 ; DEC LR13 1{% endif %} ;;
    MULT.RC.VE LR11 LR12 {{ tapmask }} LR13 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 128 ;;
{% endfor %}
dw_skip_{{ y }}:
    {% if not loop.last %}INC LR7 1 ; INC LR9 1 ;;{% else %}NOP ;;{% endif %}
{% endfor %}
{% else %}
    {{ bias('ACC.ADD', '', '') }}
    ADD LR8 LR4 LR5 ;;
input_channel:
    SET LR7 LR5 ; SET LR9 LR8 ; SET LR14 LR5 ;;
    {{ shift('LR14', kh-1) }}
kernel_row:
    BLT.S LR7 CR0 skip_row ;;
    BGE.S LR7 {{ cr.limits }}.L skip_row ;;
    SET LR11 CR0 ; SET LR13 CR0 ; SET LR12 CR0 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    {{ shift('LR11', -padding) }}
    {{ shift('LR13', padding) }}
    LD.MULT R0 LR10 {{ cr.weights }} ;;
{% for x in range(kw) %}
{% set tapmask = (x - padding) % 2 if stride == 2 else 1 %}
    MULT.RC.VE LR11 LR12 {{ tapmask }} LR13 {{ full }} {{ qi }} ; ACC.ADD {% if loop.first %}; INC LR10 1 ; LD.MULT R1 LR10 {{ cr.weights }}{% else %}; INC LR11 1 ; DEC LR13 1 ; DEC LR12 112{% endif %} ;;
    MULT.RC.VE LR11 LR12 {{ tapmask }} LR13 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 128 {% if loop.last %}; INC LR10 1 {% if digits == 3 %}; LD.MULT R0 LR10 {{ cr.weights }}{% endif %}{% endif %} ;;
{% endfor %}
{% if digits == 3 %}
    SET LR12 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    {{ shift('LR11', -padding) }}
    {{ shift('LR13', padding) }}
{% for x in range(kw) %}
    MULT.RC.VE LR11 LR12 {{ (x-padding)%2 }} LR13 {{ full }} {{ qi }} ; ACC.ADD {% if not loop.first %}; INC LR11 1 ; DEC LR13 1 ; INC LR12 16{% elif kw == 1 %}; INC LR10 1{% endif %} ;;
{% endfor %}
{% if kw > 1 %}INC LR10 1 ;;{% endif %}
{% endif %}
    B next_row ;;
skip_row:
    INC LR10 {{ digits }} ;;
next_row:
    INC LR7 1 ; INC LR9 1 ; BLT.S LR7 LR14 kernel_row ;;
    ADD LR8 LR8 {{ cr.plane_rows }} ;;
    SUB LR9 LR8 LR5 ;;
    BLT.S LR9 {{ cr.group_rows if groups == 1 else 'LR6' }} input_channel ;;
{% endif %}
{% if stride == 1 and pack == 1 %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ tail }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR5 {{ stride }} ;;
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ qo }} {{ cr.scan }} LR15 ; INC LR5 {{ stride }} ;;
{% if pack == 2 %}
    BEQ LR15 CR1 pack_rows ; INC LR15 1 ;;
    B scanline ;;
pack_rows:
{% endif %}
{% for slot in range(pack) %}
    LD.MULT.CYCLIC {{ 'LR0' if slot == 0 else 'LR15' }} {{ cr.scan }} LR0 {% if slot %}; SET LR15 CR1{% endif %} ;;
{% if stride == 2 and slot == 0 %}
    MULT.RC.VE LR0 CR1 7 LR0 {{ full }} {{ qo }} ; ACC.STRIDE 64 on off LR0 ;;
{% else %}
{% for x in range(0,out0_d3,8) %}
    {% if loop.first %}
    SET LR15 {{ cr.lane_config }} ;;
    ADDBI LRD14 4 ;;
    SET LR14 {{ cr.lane_config }} ;;
    {{ 'ADD LR12 LR14 LR14 ; ADD LR13 LR15 LR15' if stride == 2 else 'SET LR12 LR14 ; SET LR13 LR15' }} {% if slot %}; ADDBI LRD14 {{ out0_d3 }}{% endif %} ;;
    {% endif %}
    {% set step = [8, out0_d3 - x]|min %}
    MULT.RC.VE LR0 CR1 7 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD12 LRD14 0{% if not loop.first %}; ADDBI LRD12 {{ step*stride }} ; ADDBI LRD14 {{ step }}{% endif %} ;;
{% endfor %}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ tail }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR15 CR0 ;;
{% endif %}
    BLT.S LR5 {{ cr.limits }}.H scanline ;;
{% else %}
    DEC LR15 1 ;;
scalar_line:
    SET LR13 CR0 ;;
    {{ shift('LR13', -padding) }}
scalar_pixel:
    INC LR15 1 ;;
    {{ bias('AGG.SUM', 'LR15', cr.mask_config ~ '.L') }}
    ADD LR8 LR4 LR5 ;;
{% if pitch == 2 %}ADD LR8 LR8 LR5 ;;{% endif %}
scalar_channel:
    SET LR7 LR5 ; SET LR9 LR8 ;;
scalar_ky:
    BLT.S LR7 CR0 scalar_skip_ky ;;
    BGE.S LR7 {{ cr.limits }}.L scalar_skip_ky ;;
    SET LR14 CR0 ; SET LR11 LR13 ; LD.MULT.CYCLIC LR10 {{ cr.weights }} LR14 ;;
{% for d in range(1,digits) %}
    INC LR14 128 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.weights }} LR14 ;;
{% endfor %}
{% for x in range(kw) %}{{ pixel_tap(x) }}{% endfor %}
    INC LR10 1 ; B scalar_next_ky ;;
scalar_skip_ky:
    INC LR10 {{ digits }} ;;
scalar_next_ky:
    SET LR14 LR5 ;;
    {% if kh > 1 %}INC LR14 {{ kh-1 }} ;;{% endif %}
    INC LR7 1 ; INC LR9 {{ pitch }} ; BLT.S LR7 LR14 scalar_ky ;;
    ADD LR8 LR8 {{ cr.plane_rows }} ;;
    SUB LR9 LR8 LR5 ;;
{% if pitch == 2 %}SUB LR9 LR9 LR5 ;;{% endif %}
    BLT.S LR9 LR6 scalar_channel ;;
    BGE.S LR13 {{ cr.lane_config }}.H scalar_end_line ; INC LR13 {{ stride }} ;;
{% if out0_d3 > 128 %}
    SET LR14 CR0 ;;
    INC LR14 127 ;;
    BLT.S LR15 LR14 scalar_pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ; DEC LR15 128 ;;
{% endif %}
    B scalar_pixel ;;
scalar_end_line:
    INC LR5 {{ stride }} ;;
{% if pack == 2 %}
    BLT.S LR15 {{ cr.mask_config }}.H scalar_line ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ tail }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR15 CR0 ;;
    BLT.S LR5 {{ cr.limits }}.H scanline ;;
{% endif %}
    ADD LR3 LR3 {{ cr.channel_steps }}.L ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.channel_steps }}.H channel_continue ;;
    SET LR4 LR6 ; ADD LR6 LR6 {{ cr.group_rows }} ; SET LR2 CR0 ;;
channel_continue:
    BLT.S LR1 {{ cr.total_rows }} channel ;;
    HALT ;;

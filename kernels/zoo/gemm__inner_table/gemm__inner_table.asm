{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set pack = [1, 128 // n]|max %}
{% set pair = pack == 2 and in0_d3 % 2 == 0 %}
{% set reuse_pair = pair and k <= 32 and act_out0 == 'silu' %}
{% set aligned_pair = reuse_pair and in0_d0 == 1 and in0_d3 % 128 == 0 and (in0_d0, in0_d2, in0_d3) == (out0_d0, out0_d2, out0_d3) %}
{% if aligned_pair %}
    # Two adjacent pixels share the same input row at every tap. Keep the
    # first weight and the next pair's bias prefetched in separate slots.
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR9 CR0 ;;
    SET LR8 CR0 ; SET LR10 CR0 ; SET LR7 CR0 ;;
    SET LR15 CR1 ; SET LR2 CR1 ; DEC LR3 1 ;;
    INC LR2 1 ; INC LR10 128 ; INC LR7 192 ;;
    INC LR7 192 ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR7 ;;
    INC LR7 64 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    DEC LR11 1 ; INC LR13 192 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR11 ; INC LR11 1 ;;
    {% endfor %}
    LD.MULT.CYCLIC LR0 {{ cr.w }} LR10 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
    INC LR14 128 ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR14 ;;
    LD.MULT.CYCLIC LR0 {{ cr.b }} LR0 ; SET LR6 CR1 ;;
aligned_pixel:
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR15 {{ cr.b }} LR0 ; ADD LR4 LR8 CR1 ; ADD LR1 LR8 LR10 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.b }} LR0 ; ADD LR5 LR1 CR1 ; SET LR11 LR9 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    {% for tap in range(k) %}
        {% set left = 'LR8' if tap % 2 == 0 else 'LR1' %}
        {% set right = 'LR4' if tap % 2 == 0 else 'LR5' %}
        {% set next_input = 'R1' if tap % 2 == 0 else 'R0' %}
        MULT.RC.VE {{ 'LR14' if loop.first else 'LR0' }} {{ left }} 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if not loop.last %}; ADD LR11 LR11 {{ cr.pitch }} ; LD.MULT {{ next_input }} LR11 {{ cr.in0 }}{% endif %} ;;
        MULT.RC.VE {{ 'LR13' if loop.first else 'LR7' }} {{ right }} 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if not loop.first %}; INC LR6 1{% endif %} ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
        MULT.RC.VE LR0 {{ left }} 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
        MULT.RC.VE LR7 {{ right }} 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if not loop.last %}; INC LR6 3 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0{% else %}; INC.MODP2 LR8 LR2 7 ; LD.MULT R0 LR0 {{ cr.neg }} ; SET LR6 CR1{% endif %} ;;
    {% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; LD.MULT R0 LR15 {{ cr.neg }} ;;
    {% for sample in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR4 ; {% if loop.first %}SET LR4 CR0 ; LD.MULT R0 LR2 {{ cr.neg }}{% else %}INC LR4 1{% if loop.last %} ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; SET LR11 CR0{% endif %}{% endif %} ;;
    {% endfor %}
    INC LR11 23 ; LD.MULT R0 LR11 {{ cr.neg }} ; SET LR4 CR0 ;;
    {% for sample in range(4) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} ; {% if not loop.last %}INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0{% else %}LD.MULT.CYCLIC LR0 {{ cr.b }} LR0 ; INC LR3 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.out0 }} LR3 ; BNE LR8 CR0 aligned_pixel{% endif %} ;;
    {% endfor %}
    INC LR9 1 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.pitch }} aligned_pixel ;;
    HALT ;;
{% else %}
{% macro advance_pixel() %}
    INC LR2 1 ; INC LR15 1 ; INC.MODP2 LR8 CR1 7 ;;
    BNE LR8 CR0 pixel_advanced ;;
    INC LR9 1 ;;
pixel_advanced:
{% endmacro %}
{% macro mac(op='ACC.ADD', extra='') %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; {{ op }} {{ extra }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR15 CR0 ;;
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
{% if reuse_pair %}
    # Slot 3 supplies the zero lower half of the window starting at 448.
    SET LR7 CR0 ; SET LR10 CR0 ;;
    INC LR7 192 ; INC LR10 128 ;;
    INC LR7 192 ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR7 ;;
    INC LR7 64 ;;
{% endif %}
{% if act_out0 == 'hardswish' %}
    SET LR1 CR0 ;; INC LR1 3 ;; LD.MULT R0 LR1 {{ cr.neg }} ;;
    SET LR1 LR10 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
{% endif %}
pixel:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 1 ; DEC LR6 1 ;;
tile:
    LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; INC LR5 1 ; SET LR11 LR9 ;;
{% for i in range(3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} ; {% if not loop.last %}LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; INC LR5 1{% else %}LD.MULT R0 LR11 {{ cr.in0 }} {% if not reuse_pair %}; SET LR7 CR0{% endif %}{% endif %} ;;
{% endfor %}
{% if reuse_pair %}
    # Reuse each weight row for both pixels. The next input arrives in the
    # other MULT register while the current input is still being consumed.
    INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; ADD LR4 LR8 CR1 ; ADD LR1 LR8 LR10 ;;
    ADD LR5 LR1 CR1 ;;
    {% for tap in range(k) %}
        {% set left = 'LR8' if tap % 2 == 0 else 'LR1' %}
        {% set right = 'LR4' if tap % 2 == 0 else 'LR5' %}
        {% set next_input = 'R1' if tap % 2 == 0 else 'R0' %}
        MULT.RC.VE LR0 {{ left }} 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if not loop.last %}; ADD LR11 LR11 {{ cr.pitch }} ; LD.MULT {{ next_input }} LR11 {{ cr.in0 }}{% else %}; SET LR11 CR0{% endif %} ;;
        MULT.RC.VE LR7 {{ right }} 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
        MULT.RC.VE LR0 {{ left }} 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if loop.last %}; INC LR11 2 ; SET LR6 CR0{% endif %} ;;
        MULT.RC.VE LR7 {{ right }} 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if not loop.last %}; INC LR6 3 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0{% else %}; INC LR2 2 ; INC LR15 2 ; INC.MODP2 LR8 LR11 7 ; LD.MULT R0 LR6 {{ cr.neg }}{% endif %} ;;
    {% endfor %}
    BNE LR8 CR0 pair_aligned ;;
    INC LR9 1 ;;
pair_aligned:
{% elif pair %}
    # Both pixels use the same input row at each tap. Each half gets
    # both precision components before advancing to the next half.
    SET LR1 CR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ; ADD LR4 LR8 CR1 ; INC LR1 1 ;;
    {% for i in range((k + 253)//255) %}
        DEC LR7 {{ [255, k - 1 - 255*i]|min }} ;;
    {% endfor %}
    {% macro paired_products() %}
        {{ mac(extra='; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0 ; INC LR6 1') }}
        {{ mac(extra='; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0 ; INC LR6 1') }}
        MULT.RC.VE LR0 LR4 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
    {% endmacro %}
    {% if k > 1 %}
    pair_tap:
        {{ paired_products() }}
        MULT.RC.VE LR0 LR4 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ADD LR11 LR11 {{ cr.pitch }} ; LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR7 1 ;;
        LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ; BNE LR7 CR0 pair_tap ;;
    {% endif %}
        {{ paired_products() }}
        MULT.RC.VE LR0 LR4 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR2 2 ; INC LR15 2 ; INC.MODP2 LR8 LR1 7 ;;
        BNE LR8 CR0 pair_aligned ;;
        INC LR9 1 ;;
    pair_aligned:
{% else %}
{% if pack > 1 %}
slot:
{% endif %}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
{% for i in range((k + 253)//255) %}
    DEC LR7 {{ [255, k - 1 - 255*i]|min }} ;;
{% endfor %}
tap:
    {{ mac(extra='; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0 ; INC LR6 1 ; ADD LR11 LR11 ' ~ cr.pitch ~ ' ; INC LR7 1' ~ (' ; BEQ LR7 CR0 final_tap' if k > 1 else '')) }}
{% if k > 1 %}
    {{ mac(extra='; LD.MULT R0 LR11 ' ~ cr.in0) }}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ; B tap ;;
final_tap:
{% endif %}
    {{ mac() }}
{% if pack > 1 %}
    {{ advance_pixel() }}
    BEQ LR15 LR12 activate ;;
    BEQ LR6 {{ cr.weight_end }} activate ;;
    SET LR11 LR9 ; LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR7 CR0 ; B slot ;;
{% endif %}
activate:
{% endif %}
{% if act_out0 == 'silu' %}
    {% set samples = 4 %}
    {% set control = 'LR6' if reuse_pair else 'LR4' %}
    {% if not reuse_pair %}SET LR4 CR0 ; LD.MULT R0 LR4 {{ cr.neg }} ;;{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC {{ control }} 1 ; LD.MULT R0 {{ control }} {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC {{ control }} 1 ; LD.MULT R0 {{ control }} {{ cr.neg }} ; SET LR1 CR0 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
{% for i in range(samples - 1) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
{% endfor %}
    INC {{ control }} 21 ; LD.MULT R0 {{ control }} {{ cr.neg }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
{% for i in range(samples) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 {% endif %} ;;
    {% endfor %}
{% elif act_out0 == 'hardswish' %}
    SET LR1 LR10 ;; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
    SET LR4 CR0 ; SET LR1 CR0 ;; INC LR4 5 ;; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; DEC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
    SET LR7 LR10 ;; DEC LR7 2 ;;
sample:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ; BLT.S LR1 LR7 sample ;;
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    SET LR1 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
sum_samples:
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; BLT.S LR1 LR7 sum_samples ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ;;
    SET LR1 LR10 ;; INC LR1 2 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
    DEC LR1 1 ; SET LR4 CR0 ;; LD.MULT R0 LR1 {{ cr.tmp }} ; INC LR4 6 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; INC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; INC LR4 2 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD ; DEC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; INC LR4 9 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.neg }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% elif act_out0 != 'silu' %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    SET LR4 CR0 ;; INC LR4 3 ;; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% endif %}
{% set fn = 'identity' if act_out0 in ['hardswish', 'silu'] else 'generic' %}
{% if pack == 1 %}
    BEQ LR6 {{ cr.weight_end }} last_tile ;;
    ACTIVATE.QUANTIZE {{ fn }} {{ ds }} {{ oq }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.store_ds }}.L {{ oq }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    {{ advance_pixel() }}
{% else %}
    BEQ LR15 LR12 packed_tail ;;
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.store_ds }}.H {{ oq }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B pixel ;;
packed_tail:
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.store_ds }}.L {{ oq }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endif %}
    BEQ LR2 LR13 next_batch ;;
    BNE LR15 LR12 pixel ;;
    BEQ LR8 CR0 group_aligned ;;
    INC LR9 1 ;;
group_aligned:
    SET LR8 CR0 ; SET LR15 CR0 ; B pixel ;;
next_batch:
    BEQ LR8 CR0 batch_aligned ;;
    INC LR9 1 ;;
batch_aligned:
    ADD LR9 LR9 {{ cr.batch_skip }} ; SET LR2 CR0 ; SET LR15 CR0 ;;
    SET LR8 CR0 ;;
    BLT.S LR9 LR14 pixel ;;
    HALT ;;
{% endif %}

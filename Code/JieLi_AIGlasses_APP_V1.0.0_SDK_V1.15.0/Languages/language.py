#!/usr/bin/python3

import json
import os
import shutil


def get_brand_model_dict():
    """读取 language.json 并生成各语言的 .txt 文件"""
    # 确保使用脚本所在目录，而不是当前工作目录
    script_dir = os.path.dirname(os.path.abspath(__file__))
    json_path = os.path.join(script_dir, "language.json")

    if not os.path.exists(json_path):
        print(f"{json_path} not found")
        return

    with open(json_path, 'r', encoding='utf-8') as f:
        data = json.load(f)

    if not data:
        return

    # 假设第一项包含所有语言 key
    first_item = data[0]
    # 排除 "key" 字段，其他都是语言
    lang_codes = [k for k in first_item.keys() if k != "key"]

    for lang in lang_codes:
        file_path = os.path.join(script_dir, f"{lang}.txt")
        # 覆盖写入模式清空文件，或者直接删除
        if os.path.exists(file_path):
            os.remove(file_path)

        seen_keys = {}  # 用于记录当前语言文件中已写入的 Key 及其出现次数

        with open(file_path, "a", encoding="utf-8") as f:
            for item in data:
                # 使用英语作为 Key
                key_base = item.get("en")
                val = item.get(lang)

                if not key_base or not val:
                    continue

                # 处理重复 Key
                if key_base in seen_keys:
                    seen_keys[key_base] += 1
                    key_to_write = f"{key_base}_{seen_keys[key_base]}"
                else:
                    seen_keys[key_base] = 0
                    key_to_write = key_base

                # 写入 "Key" = "Value";
                # 转义: 反斜杠 → 双写, 双引号 → \", 真实换行 → \n 字面量
                escaped_key = key_to_write.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n').replace('\r', '\\r')
                escaped_val = val.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n').replace('\r', '\\r')
                f.write(f'"{escaped_key}" = "{escaped_val}";\n')


def find_str_in_file(file_path, str_to_find):
    """在文件中查找字符串，如果找到则保留该字符串之前的所有内容"""
    try:
        with open(file_path, "r", encoding="utf-8") as file:
            lines = []
            found = False
            for line in file:
                if not found:
                    lines.append(line)
                    if str_to_find in line:
                        found = True
                else:
                    break
        with open(file_path, "w", encoding="utf-8") as file:
            file.writelines(lines)

        return found
    except Exception as e:
        return False


def find_file_path():
    """查找项目中的 .lproj 目录并更新 Localizable.strings 文件"""
    # 使用脚本所在目录作为基准
    script_dir = os.path.dirname(os.path.abspath(__file__))
    # 项目 Sources 目录（包含本地化文件的目录）
    sources_path = os.path.join(os.path.dirname(script_dir), "JL_AI_Glasses", "Sources")

    # 收集所有 .lproj 目录
    target_lproj_list = []
    if os.path.exists(sources_path):
        for item in os.listdir(sources_path):
            if item.endswith(".lproj"):
                target_lproj_list.append(item)

    print(f"Found .lproj directories: {target_lproj_list}")

    # 收集所有生成的 .txt 文件
    text_list = []
    for file in os.listdir(script_dir):
        if file.endswith(".txt") and file != "readme.txt":
            text_list.append(file)

    print(f"Found language files: {text_list}")

    # 语言代码映射（txt 文件名 -> lproj 目录名）
    lang_mapping = {
        "zh": "zh-Hans",      # 简体中文
        "zh-Hans": "zh-Hans", # 简体中文
        "en": "en",           # 英语
        "en-GB": "en-GB",     # 英式英语
        "ja": "ja",           # 日语
        "ko": "ko",           # 韩语
        "fr": "fr",           # 法语
        "de": "de",           # 德语
        "es": "es",           # 西班牙语
        "it": "it",           # 意大利语
        "ru": "ru",           # 俄语
        "pt": "pt",           # 葡萄牙语
        "ar": "ar",           # 阿拉伯语
    }

    for text in text_list:
        file_path = os.path.join(script_dir, text)
        # 获取语言代码（去掉 .txt 后缀）
        lang_code = text.replace(".txt", "")
        target_lproj = lang_mapping.get(lang_code, lang_code)

        # 检查对应的 .lproj 目录是否存在
        if f"{target_lproj}.lproj" not in target_lproj_list:
            print(f"Warning: {target_lproj}.lproj not found, skipping {text}")
            os.remove(file_path)
            continue

        with open(file_path, "r", encoding="utf-8") as file:
            lines = file.readlines()
            if not lines:
                os.remove(file_path)
                continue

            first_line = lines[0].strip()
            source_content = "".join(lines[1:]) if len(lines) > 1 else ""

            # 目标文件路径
            tg_dir = os.path.join(sources_path, f"{target_lproj}.lproj")
            tg_file = os.path.join(tg_dir, "Localizable.strings")

            # 确保目标文件存在
            if not os.path.exists(tg_file):
                # 创建新的 Localizable.strings 文件
                with open(tg_file, "w", encoding="utf-8") as f:
                    f.write('/*\n')
                    f.write('  Localizable.strings\n')
                    f.write('  JL_AI_Glasses\n')
                    f.write('\n')
                    f.write('  Created by EzioChan on 2026/5/12.\n')
                    f.write('  Copyright © 2026 www.zh-jieli.com. All rights reserved.\n')
                    f.write('*/\n')
                print(f"Created new file: {tg_file}")

            # 查找第一行是否已存在
            if find_str_in_file(tg_file, first_line):
                # 追加剩余内容
                with open(tg_file, "a", encoding="utf-8") as f:
                    f.write(source_content)
                print(f"Updated: {tg_file}")
            else:
                # 第一行不存在，追加全部内容
                with open(tg_file, "a", encoding="utf-8") as f:
                    f.write(first_line + "\n")
                    f.write(source_content)
                print(f"Appended to: {tg_file}")

        # 删除临时的 txt 文件
        os.remove(file_path)

    return


def copy_file():
    """主入口函数"""
    get_brand_model_dict()
    find_file_path()
    print("done.")


if __name__ == "__main__":
    copy_file()
